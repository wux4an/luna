-- A column added.
return {
    up = [[ALTER TABLE users ADD COLUMN role TEXT NOT NULL DEFAULT 'reader']],
    down = [[ALTER TABLE users DROP COLUMN role]],
}
