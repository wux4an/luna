-- binaries.sh: skip (compiles a C helper with luna cc and reads build/tzdata/)
-- @std.datetime's zones against an independent implementation: musl's
-- localtime, compiled into a helper with `luna cc` on the spot and given
-- the same TZif files (build/tzdata/zoneinfo/, written by the build).
-- Every transition (±1 s) and a monthly sample from 1900 to 2100 must give
-- the same offset, DST flag and abbreviation. Run from the repository root.
local datetime = require("@std.datetime")
local env = require("@std.env")
local fs = require("@std.fs")
local process = require("@std.process")
local test = require("@std.test")

local LUNA = os.getenv("LUNA") or assert(env.executable())
local ZONEINFO = "build/tzdata/zoneinfo"
local ZONES = {"America/New_York", "Europe/Madrid", "Australia/Lord_Howe", "Asia/Kathmandu", "America/Sao_Paulo",
               "Africa/Casablanca", "Pacific/Chatham", "America/Santiago", "Europe/Dublin", "Asia/Tehran"}

local HELPER = [[
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
int main(void) {
    long long t;
    while (scanf("%lld", &t) == 1) {
        time_t v = (time_t)t;
        struct tm tm;
        localtime_r(&v, &tm);
        printf("%lld %ld %d %s\n", t, tm.tm_gmtoff, tm.tm_isdst > 0, tm.tm_zone);
    }
    return 0;
}
]]

test("offsets, DST flags and abbreviations agree with musl's localtime", function()
    assert(fs.is_dir(ZONEINFO), "build/tzdata/zoneinfo missing: build with xmake, run from the root")
    local dir = assert(fs.temp_dir())
    assert(fs.write(dir .. "/helper.c", HELPER))
    assert(process.run({LUNA, "cc", "-O2", "-o", dir .. "/helper", dir .. "/helper.c"}))
    local mismatches = {}
    for _, name in ipairs(ZONES) do
        local zone = assert(datetime.zone(name))
        -- Instants: around every transition, and the first of each month.
        local instants = {}
        for _, t in ipairs(zone.data.times) do
            if t > -2208988800 and t < 4102444800 then
                instants[#instants + 1] = t - 1
                instants[#instants + 1] = t
            end
        end
        local month = datetime.datetime({year = 1900, month = 1, day = 1}, "UTC")
        while month.year < 2100 do
            instants[#instants + 1] = month:timestamp()
            month = month:add({months = 1})
        end
        local input = {}
        for i, t in ipairs(instants) do input[i] = ("%d"):format(t) end
        local tz = fs.realpath(ZONEINFO) .. "/" .. name
        local result = assert(process.run({dir .. "/helper"}, {stdin = table.concat(input, "\n") .. "\n", env = {TZ = tz}}))
        for line in result.stdout:gmatch("[^\n]+") do
            local t, offset, dst, abbr = line:match("^(%-?%d+) (%-?%d+) (%d) (.+)$")
            t, offset = tonumber(t), tonumber(offset)
            local ours = datetime.from_timestamp(t, zone)
            local _, our_abbr, our_dst = zone:at(t)
            if ours.offset ~= offset or our_abbr ~= abbr or our_dst ~= (dst == "1") then
                mismatches[#mismatches + 1] = ("%s %d: musl %d %s %s, ours %d %s %s"):format(name, t, offset, dst,
                    abbr, ours.offset, tostring(our_dst), our_abbr)
                if #mismatches > 20 then break end
            end
        end
    end
    fs.remove(dir, {recursive = true})
    test.eq(mismatches, {})
end)
