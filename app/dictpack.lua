-- Optional StarDict downloads. Each archive is pinned to a release and digest.
local ffi = require("ffi")
ffi.cdef("intptr_t readlink(const char *path, char *buf, size_t size);")
local M = {}

M.catalog = {
    {
        name = "Português", stem = "pt-pt", folder = "ereaderds-portuguese",
        url = "https://github.com/DanielGregorini/koreader-dicts/releases/download/v1.3.0/pt-pt.zip",
        size = 6641354,
        sha256 = "75bcc638fb3ab30f91247a5cab21759fccd55334d7c9d4c9d4a9c2f1027a9ae5",
    },
    {
        name = "Español", stem = "es-es", folder = "ereaderds-spanish",
        url = "https://github.com/DanielGregorini/koreader-dicts/releases/download/v1.3.0/es-es.zip",
        size = 11743165,
        sha256 = "d6856818b4982ac849c1b924c70b11bea0fb06f30da18a5127622195894a7c9b",
    },
}

function M.directory(pack, books)
    return books .. "/Dictionaries/" .. pack.folder
end

local function pack_files(pack, dir)
    -- Do not follow a manually created link when cleaning up downloaded files.
    assert(ffi.C.readlink(dir, ffi.new("char[1]"), 1) < 0, "dictionary folder is a symbolic link")
    local allowed = { LICENSE = true, ATTRIBUTION = true }
    for _, suffix in ipairs({ ".ifo", ".idx", ".idx.gz", ".dict", ".dict.dz", ".syn" }) do
        allowed[pack.stem .. suffix] = true
    end
    local files = require("sysfs").ls(dir, true)
    for _, name in ipairs(files) do
        assert(allowed[name], "unexpected file in dictionary folder: " .. name)
    end
    return files
end

local function clear_stage(pack, stage)
    if not require("android").is_dir(stage) then return end
    for _, name in ipairs(pack_files(pack, stage)) do
        assert(os.remove(stage .. "/" .. name))
    end
    assert(os.remove(stage))
end

function M.install(pack, archive, books)
    assert(require("updater").verify(archive, pack.sha256), "dictionary checksum mismatch")
    local Android = require("android")
    local root = books .. "/Dictionaries"
    local dest, stage = M.directory(pack, books), books .. "/." .. pack.folder .. ".part"
    assert(not Android.is_dir(dest), "dictionary already installed")
    clear_stage(pack, stage)
    Android.mkdir(root)

    local z = assert(require("zip").open(archive))
    local prefix = (pack.archive_dir or pack.stem) .. "/"
    local files = { pack.stem .. ".ifo", "LICENSE", "ATTRIBUTION" }
    local ok, err = pcall(function()
        Android.mkdir(stage)
        local index = z.entries[prefix .. pack.stem .. ".idx"] and ".idx" or ".idx.gz"
        local definitions = z.entries[prefix .. pack.stem .. ".dict.dz"] and ".dict.dz" or ".dict"
        files[#files + 1] = pack.stem .. index
        files[#files + 1] = pack.stem .. definitions
        if z.entries[prefix .. pack.stem .. ".syn"] then
            files[#files + 1] = pack.stem .. ".syn"
        end
        for _, name in ipairs(files) do
            local data = assert(z:read(prefix .. name))
            if name == pack.stem .. ".ifo" then
                local count
                data, count = data:gsub("(\nbookname=)[^\r\n]+", function(key) return key .. pack.name end)
                assert(count == 1, "invalid dictionary metadata")
            end
            local f = assert(io.open(stage .. "/" .. name, "wb"))
            local wrote = f:write(data)
            local closed = f:close()
            assert(wrote and closed, "couldn't write the dictionary")
        end
        -- The existing scanner sees the dictionary only after all files are in place.
        assert(os.rename(stage, dest))
    end)
    z:close()
    if not ok then
        pcall(clear_stage, pack, stage)
        error(err, 0)
    end
end

function M.remove(pack, books)
    local dest, stage = M.directory(pack, books), books .. "/." .. pack.folder .. ".part"
    pack_files(pack, dest)
    clear_stage(pack, stage)
    -- Move the whole dictionary out of the scanner's path before deleting any file.
    assert(os.rename(dest, stage))
    return pcall(clear_stage, pack, stage)
end

return M
