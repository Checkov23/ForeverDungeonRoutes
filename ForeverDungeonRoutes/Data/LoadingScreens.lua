local _, DR = ...

-- The loading picture of every dungeon and raid, as the game itself has it (the number of its file in the Forever client,
-- build 1.60.1.71619: tables Map and LoadingScreens): the window styles with pictures show it as a banner and on the cards
-- of the dungeon choice. Nothing of it comes with the addon. The older ones are square files of a 4:3 picture with the
-- game's logo and a frame of parchment above and below, the new ones (wide) ink drawings with clear strips there: what a
-- style shows is cut from the band between (DR.DungeonArt). at = where across the picture its subject stands, color = the
-- accent a style takes from it.
DR.LoadingScreens = {
	ragefire = { file = 131862, color = { 0.96, 0.49, 0.27 } },
	hallofthanes = { file = 7963781, wide = true, color = { 0.96, 0.67, 0.33 } },
	ruinsoflordaeron = { file = 7963782, wide = true, color = { 0.63, 0.96, 0.78 }, at = 0.64 },
	deadmines = { file = 131833, color = { 0.53, 0.95, 0.96 }, at = 0.54 },
	wailingcaverns = { file = 131882, color = { 0.42, 0.87, 0.68 }, at = 0.52 },
	shadowfang = { file = 131869, color = { 0.63, 0.92, 0.96 }, at = 0.4 },
	excavationsite = { file = 7963777, wide = true, color = { 0.98, 0.66, 0.46 } },
	blackfathom = { file = 131823, color = { 0.38, 0.8, 0.88 }, at = 0.42 },
	stockade = { file = 131870, color = { 0.63, 0.79, 0.96 } },
	dalaran = { file = 7963775, wide = true, color = { 0.86, 0.62, 0.98 }, at = 0.62 },
	razorfenkraul = { file = 131865, color = { 0.96, 0.72, 0.4 } },
	gnomeregan = { file = 131841, color = { 0.62, 0.96, 0.87 }, at = 0.55 },
	sm_graveyard = { file = 131852, color = { 0.44, 0.96, 0.73 } },
	sm_library = { file = 131852, color = { 0.44, 0.96, 0.73 } },
	drownedcity = { file = 7963741, wide = true, color = { 0.5, 0.85, 0.96 } },
	sm_armory = { file = 131852, color = { 0.44, 0.96, 0.73 } },
	razorfendowns = { file = 131864, color = { 0.52, 0.84, 0.92 } },
	sm_cathedral = { file = 131852, color = { 0.44, 0.96, 0.73 } },
	kroldok = { file = 7963780, wide = true, color = { 0.72, 0.63, 0.96 } },
	uldaman = { file = 131876, color = { 0.62, 0.9, 0.62 } },
	zulfarrak = { file = 131885, color = { 0.96, 0.63, 0.3 }, at = 0.46 },
	alcazprison = { file = 7963734, wide = true, color = { 0.7, 0.96, 0.61 } },
	maraudon = { file = 131850, color = { 0.63, 0.96, 0.76 } },
	sunkentemple = { file = 131872, color = { 0.97, 0.76, 0.32 } },
	blackrockdepths = { file = 131824, color = { 1, 0.52, 0.26 } },
	diremaul_east = { file = 131835, color = { 0.93, 0.62, 0.68 } },
	lowerblackrock = { file = 131825, color = { 0.96, 0.71, 0.4 }, at = 0.44 },
	upperblackrock = { file = 131825, color = { 0.96, 0.71, 0.4 }, at = 0.44 },
	blackmawhold = { file = 7963784, wide = true, color = { 0.96, 0.74, 0.31 }, at = 0.6 },
	diremaul_west = { file = 131835, color = { 0.93, 0.62, 0.68 } },
	diremaul_north = { file = 131835, color = { 0.93, 0.62, 0.68 } },
	scholomance = { file = 131868, color = { 0.88, 0.84, 0.46 } },
	stratholme = { file = 131871, color = { 0.96, 0.56, 0.33 } },
	shapersterrace = { file = 7963783, wide = true, color = { 0.96, 0.88, 0.47 } },
	barrowdeeps = { file = 7963774, wide = true, color = { 0.73, 0.63, 0.96 } },
	hyjalsummit = { file = 7963778, wide = true, color = { 0.86, 0.86, 0.36 } },
	onyxia = { file = 131863, color = { 0.39, 0.96, 0.73 }, at = 0.6 },
	moltencore = { file = 131851, color = { 1, 0.46, 0.24 } },
	blackwinglair = { file = 131827, color = { 1, 0.55, 0.27 } },
	zulgurub = { file = 131886, color = { 0.6, 0.88, 0.48 } },
	ruinsofahnqiraj = { file = 131818, color = { 0.96, 0.73, 0.43 }, at = 0.38 },
	templeofahnqiraj = { file = 131819, color = { 0.86, 0.58, 0.96 }, at = 0.42 },
	naxxramas = { file = 131854, color = { 0.63, 0.95, 0.96 }, at = 0.46 },
}

local RATIO, WIDE_RATIO = 4 / 3, 2992 / 1684
local BAND, WIDE_BAND = { 0.24, 0.795 }, { 0.165, 0.835 }

-- Puts a dungeon's picture on a texture, cut to a shape (width by height) without stretching it. part: how much of the
-- height to use (1 = all; less comes closer), v: where in the band that part stands (0 top, 1 bottom). Returns whether the
-- game has the picture.
function DR.DungeonArt(texture, key, width, height, part, v)
	local art = DR.LoadingScreens[key]
	if not art or texture:SetTexture(art.file, "CLAMP", "CLAMP", "TRILINEAR") == false then return false end
	local ratio, band = art.wide and WIDE_RATIO or RATIO, art.wide and WIDE_BAND or BAND
	local high = (band[2] - band[1]) * (part or 1)
	local wide = high * (width / math.max(1, height)) / ratio
	if wide > 1 then
		high = high / wide
		wide = 1
	end
	local left = DR.Clamp((art.at or 0.5) - wide / 2, 0, 1 - wide)
	local top = band[1] + (band[2] - band[1] - high) * (v or 0.5)
	texture:SetTexCoord(left, left + wide, top, top + high)
	return true
end
