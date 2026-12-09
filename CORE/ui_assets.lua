--!nocheck
local Assets = {}

local ICONS = {
    send = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAXUlEQVR42u3WOQoAIAxEUe9/UK8RKxtBXLIpMx/Sv0JMSmHs5USkpgP6pANSECMgHDIDhEFWAHfILsANcQJwgdwATCEagAlCC1BDvgdgPkLMjwhvGWEeJJhHKWMRNfQXMGTJGNIcAAAAAElFTkSuQmCC",
    attach = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAaklEQVR42u2W2Q0AIAhD2X9Q18AF/OBopJo28U/heUHNJKkgd1+nMZL0Ckw2ORQiGxQK0QnUhkDsohwjujAyrwRBA4AGhd8b8qT4ATpFSABvvYHxb6hKSNGMKNoxhSGhsGQUppTClkvfagO7+JGPJajt6wAAAABJRU5ErkJggg==",
    settings = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAbklEQVR42mNgGAWjYBQQAf7///8MGQ+o5XR1BMwySSnZ/8iYLo5A9i0uB5CCh54DBjwKyEmENEuo5Fg+9HMLOQkNX2Ideg4YtLkFVyKjSyIkZAldLKdboUROQqNZXTAgDhjy9cLwbJ6NglEwLAEAbg/6i75NBJsAAAAASUVORK5CYII=",
}

local ROOT = "workspace/hc_icons"

local function ensure()
    if not isfolder(ROOT) then
        pcall(makefolder, ROOT)
    end
end

function Assets.icon(name)
    if type(getcustomasset) ~= "function" or type(writefile) ~= "function" then
        return nil
    end
    local b64 = ICONS[name]
    if not b64 then
        return nil
    end
    ensure()
    local path = ROOT .. "/" .. name .. ".png"
    if not isfile(path) then
        local ok, data = pcall(function() return crypt.base64decode(b64) end)
        if not ok or type(data) ~= "string" then
            return nil
        end
        if not pcall(writefile, path, data) then
            return nil
        end
    end
    local ok, asset = pcall(function() return getcustomasset(path) end)
    return ok and asset or nil
end

return Assets
