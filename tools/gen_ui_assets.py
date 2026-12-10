import base64
import os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
icons = {}
sources = {
    "send": "send_mit.png",
    "attach": "attach_mit.png",
    "settings": "settings_mit.png",
}
for name, filename in sources.items():
    with open(os.path.join(root, "Image", "icons", filename), "rb") as f:
        icons[name] = base64.b64encode(f.read()).decode()

lines = ["--!nocheck", "local Assets = {}", "", "local ICONS = {"]
for name, b64 in icons.items():
    lines.append('    ' + name + ' = "' + b64 + '",')
lines += [
    "}",
    "",
    'local ROOT = "workspace/hc_icons"',
    "",
    "local function ensure()",
    "    if not isfolder(ROOT) then",
    "        pcall(makefolder, ROOT)",
    "    end",
    "end",
    "",
    "function Assets.icon(name)",
    '    if type(getcustomasset) ~= "function" or type(writefile) ~= "function" then',
    "        return nil",
    "    end",
    "    local b64 = ICONS[name]",
    "    if not b64 then",
    "        return nil",
    "    end",
    "    ensure()",
    '    local path = ROOT .. "/" .. name .. ".png"',
    "    if not isfile(path) then",
    "        local ok, data = pcall(function() return crypt.base64decode(b64) end)",
    '        if not ok or type(data) ~= "string" then',
    "            return nil",
    "        end",
    "        if not pcall(writefile, path, data) then",
    "            return nil",
    "        end",
    "    end",
    "    local ok, asset = pcall(function() return getcustomasset(path) end)",
    "    return ok and asset or nil",
    "end",
    "",
    "return Assets",
]
out = os.path.join(root, "CORE", "ui_assets.lua")
with open(out, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print("WROTE", out, os.path.getsize(out))