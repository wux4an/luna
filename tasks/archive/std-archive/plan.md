# Plan: @std.archive

Spec: [internals/specs/std-archive.md](../../../internals/specs/std-archive.md).

Dependency order: the fixtures the real tools make come first, so every
reader is tested against what exists in the world, not against luna's
own writer; tar before zip (simpler framing, and the stream contract the
HTTP and net cases need); each format's reader before its writer, so
round trips have an independent check; the safe extraction both formats
share after both readers; the convenience module last; a security
review closes the work, as extraction is the module's attack surface.

1. **Fixtures** — `tests/std/archive_data/make.sh` (an Alpine
   container): GNU tar (v7, ustar, pax, GNU long names, gzip and zstd),
   bsdtar, Info-ZIP zip (deflate, store, zip64, data descriptors from a
   pipe, a stub before the archive), hostile archives (`..`, absolute
   names, links out, a hard link to /etc/passwd, setuid, a device, a
   bomb) written with Python's tarfile and zipfile, damaged ones; a
   manifest of what each holds.
2. **tar reader** — `@std.archive.tar`'s reader over a path, a string or
   a stream; compression detected; headers, pax, GNU long names,
   base-256; `next`, `entries`, `read`, `read_all`; every error code.
3. **tar writer** — ustar and pax headers, gzip and zstd, a path, a
   stream or memory; `add`, `add_file`, `add_dir`, `add_symlink`,
   `finish`; round trips through the reader; reproducible bytes.
4. **zip reader** — end of central directory, zip64, local headers
   checked, store and deflate, CRC, `find`; every error code.
5. **zip writer** — deflate or store, zip64, data descriptors, modes,
   UTF-8 names, timestamps; round trips.
6. **Extraction** — `@std.archive.internal.extract` and each format's
   `extract` and `list`: the refusals, the limits, `strip`, `filter`,
   `overwrite`, modes.
7. **@std.archive** — detection, `open`, `extract`, `create` (walk,
   `base`, `follow`, `mtime`, the temporary and rename), `list`, `writer`.
8. Checkpoint: every suite, bootstrap, adversarial security review of
   extraction and the readers.
9. **Docs** — AGENTS.md, README, the round 4 map, the spec's decisions.
10. Final checkpoint: every suite (cross included), bootstrap, interop
    (the tools read what luna writes), binary sizes; archive the plan.

Risks: the extraction checks (symlink races within one run, hard links,
`strip` making names collide); zip's ambiguous fields (sizes in the local
header when a data descriptor follows, zip64 extra fields with only some
values); pax and GNU records that disagree; speed of moving large
entries through Lua strings (pieces of 64 KiB, no growing string).
