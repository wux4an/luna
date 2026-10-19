---@diagnostic disable: undefined-global
-- A function migration: helpers come in through env (no require).
return {
    up = function(tx)
        for _, email in ipairs(seed_emails()) do
            tx:sql("INSERT INTO users (email) VALUES (?)", {email})
        end
    end,
    down = function(tx)
        tx:sql("DELETE FROM users WHERE email LIKE ?", {"%@seed"})
    end,
}
