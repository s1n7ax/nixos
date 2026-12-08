--- @sync entry
-- Bound to `o`: on an image, open nsxiv on it with every image of the folder,
-- in the order yazi shows them, so nsxiv can step to the next and previous one.
-- On anything else, fall back to yazi's normal `open`.

-- Nix replaces the placeholder below with the store path of nsxiv.
local NSXIV = "@nsxiv@"

-- Off-screen files have no MIME type yet (yazi works it out lazily), so the
-- folder is filtered by extension.
local IMAGE_EXTENSIONS = {
	jpg = true,
	jpeg = true,
	png = true,
	gif = true,
	webp = true,
	bmp = true,
	tif = true,
	tiff = true,
	avif = true,
	heic = true,
	heif = true,
	jxl = true,
}

local function is_image_name(name)
	local ext = name:match("%.([^.]+)$")
	return ext ~= nil and IMAGE_EXTENSIONS[ext:lower()] == true
end

local function entry()
	local folder = cx.active.current
	local hovered = folder.hovered
	local mime = hovered and not hovered.cha.is_dir and hovered:mime() or ""
	if not mime:find("^image/") then
		ya.emit("open", {})
		return
	end

	local hovered_path = tostring(hovered.url)
	local paths, start = {}, nil
	for i = 1, #folder.files do
		local file = folder.files[i]
		local path = tostring(file.url)
		-- nsxiv -i reads one name per line, so a name with a newline can't be passed.
		local listable = not file.cha.is_dir and not path:find("\n", 1, true)
		if path == hovered_path then
			start = #paths + 1
			paths[start] = path
		elseif listable and is_image_name(file.name) then
			paths[#paths + 1] = path
		end
	end
	if start == nil or hovered_path:find("\n", 1, true) then
		ya.emit("open", {})
		return
	end

	-- The list goes to nsxiv on stdin from a file: one shell argument is capped
	-- at 128 KiB, too small for a folder of a few thousand photos.
	local list_path = os.tmpname()
	local list, err = io.open(list_path, "w")
	if not list then
		ya.notify({ title = "Open images", content = tostring(err), level = "error", timeout = 5 })
		return
	end
	list:write(table.concat(paths, "\n"), "\n")
	list:close()

	-- The list file is opened as stdin and removed before nsxiv starts. nsxiv
	-- runs orphaned: a child spawned from the plugin is killed when it returns.
	local quoted = ya.quote(list_path)
	ya.emit("shell", {
		string.format("{ rm -f -- %s; exec %s -i -n %d; } < %s", quoted, ya.quote(NSXIV), start, quoted),
		orphan = true,
	})
end

return { entry = entry }
