-- luna task seed: downloads the seed of scripts/seed.lock for this machine, checks its sha256 and unpacks it into
-- build/seed/ (internals/specs/release-pipeline.md, phase 5). `luna task gen0` makes gen 0 from it.
package.path = "./?.lua;" .. package.path
require("scripts.lib.seed").fetch()
