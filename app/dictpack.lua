-- Optional StarDict downloads. Each archive is pinned to a release and digest.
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

function M.install(pack, archive, books)
    assert(require("updater").verify(archive, pack.sha256), "dictionary checksum mismatch")
    local Android = require("android")
    local root = books .. "/Dictionaries"
    local dest, stage = root .. "/" .. pack.folder, books .. "/." .. pack.folder .. ".part"
    assert(not Android.is_dir(dest), "dictionary already installed")
    Android.mkdir(root)
    Android.mkdir(stage)

    local z = assert(require("zip").open(archive))
    local prefix = (pack.archive_dir or pack.stem) .. "/"
    local files = { pack.stem .. ".ifo", "LICENSE", "ATTRIBUTION" }
    local function clean_stage()
        for _, suffix in ipairs({ ".ifo", ".idx", ".idx.gz", ".dict", ".dict.dz", ".syn" }) do
            os.remove(stage .. "/" .. pack.stem .. suffix)
        end
        os.remove(stage .. "/LICENSE")
        os.remove(stage .. "/ATTRIBUTION")
    end
    local ok, err = pcall(function()
        clean_stage()   -- a previous run may have stopped before the directory was moved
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
        clean_stage()
        os.remove(stage)
        error(err, 0)
    end
end

return M
