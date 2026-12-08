# RSS after boot (MB), from run.sh raw files in this folder
 (RSS in MB after boot; one primLoad per app vs chunks of 500; 8-function modules, ~15 KB JIT code each)

| N modules | 27 arm64 one / c500 | 27 amd64 one / c500 | 28 arm64 one / c500 | 29 arm64 one / c500 |
|---|---|---|---|---|
| 2,500 | 405 / 218 | 398 / 236 | 345 / 216 | 347 / 226 |
| 5,000 | 745 / 315 | 705 / 340 | 633 / 350 | 627 / 339 |
| 10,000 | 1,420 / 491 | 1,329 / 525 | 1,200 / 607 | 1,156 / 561 |
| 20,000 | 2,767 / 853 | 2,585 / 934 | 2,318 / 984 | 2,279 / 990 |
| 40,000 | 5,457 / 1,581 | 5,003 / 1,714 | 4,383 / 1,670 | 4,436 / 1,727 |
