# Darwin sandbox = true triage: regclient, okteto, fosrl-olm (aarch64-darwin)

Nixpkgs base a39616e2c1c51a6ce9c7476f98004d7c4723dc06, macos-latest.

- 48878578692: master, sandbox true. okteto ok, fosrl-olm ok, regclient fails (10 min test timeout).
- 48888929614: regclient debug logging, short reads (512 of 1262 bytes).
- 48981974945: probe in the sandbox: http.ServeContent of an *os.File (sendfile) truncates at 512 bytes; bytes.Reader and a file hidden behind io.ReadSeeker are fine.
- 48986578037: fix (gosb/fix.patch, wraps olareg file readers in preCheck on Darwin), sandbox true and false: both ok (master true failed after 653 s).
- okteto 3.25.0 and olm 1.10.2 on master pass; the failures in the bump PR logs (x509 OSStatus -26276 trust evaluation, /usr/bin/security exec) appear only in newer versions.
