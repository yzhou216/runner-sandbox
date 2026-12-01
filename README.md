# cinq r26: tutorial key batch retry, 4 builds and a forced drop

Commit 0568d4327 (`change` in doc/tutorial/shots/helpers.sh) on ubuntu-latest.
Run 46657229535: four builds of `new`, one `drop` (first batch skipped), one
`base` (master f514b673e).  Every image differs from base by under 3200 pixels
(timer digits), the drop build included, so the retry repaired it.  Earlier
runs 46624133164, 46627946777 (before-image taken too early, drop not
repaired), 46631466731 (debug log) led to the settle loop.
