---
title: Cookbook
order: 70
---

# Cookbook

Each recipe solves one problem in about ten to thirty lines. The code runs as it is, and its output is shown under it.

- [Read a JSON file into a table](readjson.md): decode JSON and check the result.
- [Read flags and arguments](args.md): parse flags without printing help on a wrong argument.
- [Retry a call with backoff](retry.md): wait longer after each failed try.
- [Read the last lines of a file](tail.md): keep only the lines that you need in memory.
- [Serve a folder of files](static.md): answer requests for files with a middleware.
- [Insert a row or update it](upsert.md): write a row in one statement.
- [Run work on several threads](workers.md): run functions in threads and collect the results.
- [Hash a large file in parts](hashfile.md): read and hash a file of any size.
- [Convert CSV to JSON](csvjson.md): turn rows with a header into JSON objects.
- [Extract a zip archive safely](unzip.md): extract an archive into an empty directory.
- [Stop cleanly on Ctrl-C](shutdown.md): end a loop on a signal and close what is open.
- [Limit how often a call runs](ratelimit.md): allow short bursts and a steady rate.
