// SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
//
// SPDX-License-Identifier: AGPL-3.0-or-later

//! Files in the local filesystem, named by a path, or in an object store such
//! as S3, named by a URL.
//!
//! Each object store takes its settings and credentials from the environment
//! variables that the `object_store` crate reads, such as `AWS_ENDPOINT`,
//! `AWS_ACCESS_KEY_ID`, and `AWS_SECRET_ACCESS_KEY` for S3 and the stores
//! compatible with it.  An object passes through a temporary file in the
//! system's temporary directory, so that formats read and write it as they
//! do a local file.  The functions here block until a transfer ends, so a
//! caller running in an async runtime must call them from a blocking task.

use std::{
    borrow::Cow,
    ffi::{OsStr, OsString},
    fmt,
    fs::{self, File},
    io::{Seek, Write},
    path::{Path, PathBuf},
    process,
    sync::{Arc, LazyLock},
};

use anyhow::{Result, anyhow, bail, ensure};
use futures_util::TryStreamExt;
use object_store::{
    ObjectStore, ObjectStoreExt, ObjectStoreScheme, aws::AmazonS3Builder,
    azure::MicrosoftAzureBuilder, buffered::BufWriter, gcp::GoogleCloudStorageBuilder,
    http::HttpBuilder,
};
use tokio::{io::AsyncWriteExt, runtime::Runtime};
use url::Url;

/// Runtime that drives the requests to object stores.  It lives as long as
/// geoai, since the connections a store keeps open belong to it.
static RUNTIME: LazyLock<Runtime> = LazyLock::new(|| {
    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .expect("cannot start the runtime for object stores")
});

#[derive(Clone, Debug)]
pub enum Location {
    File(PathBuf),
    Object {
        url: Url,
        store: Arc<dyn ObjectStore>,
        /// Path of the object within its bucket
        path: object_store::path::Path,
    },
}

impl Location {
    /// Location written as `text`: a URL if it contains `://`, such as
    /// `s3://bucket/flood.tif`, and otherwise a local path.  A `file://` URL
    /// also names a local path.
    pub fn parse(text: &str) -> Result<Self> {
        if !text.contains("://") {
            return Ok(Self::File(text.into()));
        }
        let url = Url::parse(text)?;
        let (scheme, path) = ObjectStoreScheme::parse(&url)?;
        match scheme {
            ObjectStoreScheme::Local => url
                .to_file_path()
                .map(Self::File)
                .map_err(|()| anyhow!("{url} names no local path")),
            scheme => Ok(Self::Object {
                store: store(&scheme, &url)?,
                url,
                path,
            }),
        }
    }

    /// Open the file for reading.  An object is downloaded whole to a
    /// temporary file first, which is removed once closed.
    pub fn open(&self) -> Result<File> {
        match self {
            Self::File(path) => Ok(File::open(path)?),
            Self::Object { store, path, .. } => {
                let mut file = tempfile::tempfile()?;
                RUNTIME.block_on(async {
                    let mut chunks = store.get(path).await?.into_stream();
                    while let Some(chunk) = chunks.try_next().await? {
                        file.write_all(&chunk)?;
                    }
                    anyhow::Ok(())
                })?;
                file.rewind()?;
                Ok(file)
            }
        }
    }

    /// Write the file whole with `write`, which receives an empty file to
    /// write to.  The result replaces any file at the location only once
    /// complete, so a failed write leaves that file as it was.  A local file
    /// is written beside its location and renamed, and an object is written
    /// to a temporary file and then uploaded, in parts if it is large.
    pub fn write_with(&self, write: impl FnOnce(&mut File) -> Result<()>) -> Result<()> {
        match self {
            Self::File(path) => {
                let temporary = Temporary::beside(path);
                write(&mut File::create(&temporary.path)?)?;
                fs::rename(&temporary.path, path)?;
            }
            Self::Object { store, path, .. } => {
                let mut file = tempfile::tempfile()?;
                write(&mut file)?;
                file.rewind()?;
                RUNTIME.block_on(upload(store, path, file))?;
            }
        }
        Ok(())
    }

    /// Ensure that the directory of a local file exists.  Whether an object
    /// can be written is only known once it is.
    pub fn check_writable(&self) -> Result<()> {
        if let Self::File(path) = self {
            let directory = path
                .parent()
                .filter(|parent| !parent.as_os_str().is_empty())
                .unwrap_or(Path::new("."));
            ensure!(
                directory.is_dir(),
                "{} is not a directory",
                directory.display()
            );
        }
        Ok(())
    }

    pub fn extension(&self) -> Option<&str> {
        match self {
            Self::File(path) => path.extension().and_then(OsStr::to_str),
            Self::Object { path, .. } => path.extension(),
        }
    }

    /// Name of the file without its extension.
    pub fn stem(&self) -> Option<Cow<'_, str>> {
        let stem = match self {
            Self::File(path) => path.file_stem()?,
            Self::Object { path, .. } => Path::new(path.filename()?).file_stem()?,
        };
        Some(stem.to_string_lossy())
    }
}

impl fmt::Display for Location {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::File(path) => write!(formatter, "{}", path.display()),
            Self::Object { url, .. } => write!(formatter, "{url}"),
        }
    }
}

/// Store that holds the object at `url`, configured by the environment.
fn store(scheme: &ObjectStoreScheme, url: &Url) -> Result<Arc<dyn ObjectStore>> {
    Ok(match scheme {
        ObjectStoreScheme::AmazonS3 => {
            Arc::new(AmazonS3Builder::from_env().with_url(url.as_str()).build()?)
        }
        ObjectStoreScheme::GoogleCloudStorage => Arc::new(
            GoogleCloudStorageBuilder::from_env()
                .with_url(url.as_str())
                .build()?,
        ),
        ObjectStoreScheme::MicrosoftAzure => Arc::new(
            MicrosoftAzureBuilder::from_env()
                .with_url(url.as_str())
                .build()?,
        ),
        ObjectStoreScheme::Http => Arc::new(
            HttpBuilder::new()
                .with_url(&url[..url::Position::BeforePath])
                .build()?,
        ),
        _ => bail!("unsupported URL scheme `{}`", url.scheme()),
    })
}

/// Upload `file` as the object at `path` in `store`, in parts if it is
/// large, and abandon the parts already uploaded if that fails.
async fn upload(
    store: &Arc<dyn ObjectStore>,
    path: &object_store::path::Path,
    file: File,
) -> Result<()> {
    let mut upload = BufWriter::new(Arc::clone(store), path.clone());
    let uploaded = async {
        tokio::io::copy(&mut tokio::fs::File::from_std(file), &mut upload).await?;
        upload.shutdown().await
    }
    .await;
    if uploaded.is_err() {
        // The error of the upload tells more than one of abandoning it
        let _ = upload.abort().await;
    }
    Ok(uploaded?)
}

/// Hidden file beside the one it is written to replace, removed when dropped
/// unless it was renamed, so a failed write leaves no partial file.
struct Temporary {
    path: PathBuf,
}

impl Temporary {
    fn beside(target: &Path) -> Self {
        let mut name = OsString::from(".");
        name.push(target.file_name().unwrap_or_default());
        name.push(format!(".{}.tmp", process::id()));
        Self {
            path: target.with_file_name(name),
        }
    }
}

impl Drop for Temporary {
    fn drop(&mut self) {
        // Already renamed, or the write failed with a more telling error
        let _ = fs::remove_file(&self.path);
    }
}
