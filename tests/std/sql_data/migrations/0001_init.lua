-- The first migration of tests/std/sql_test.lua: two tables.
return {
    up = [[
        CREATE TABLE users (id INTEGER PRIMARY KEY, email TEXT NOT NULL UNIQUE) STRICT;
        CREATE TABLE posts (id INTEGER PRIMARY KEY, author_id INTEGER NOT NULL REFERENCES users (id), title TEXT NOT NULL) STRICT;
    ]],
    down = [[DROP TABLE posts; DROP TABLE users;]],
}
