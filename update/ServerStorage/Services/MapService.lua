-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Variables
local Packages = ReplicatedStorage:WaitForChild("Packages")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local MapAssets = Shared:WaitForChild("MapAssets")

local Signal = require(Packages:WaitForChild("Signal"))
local Net = require(Packages:WaitForChild("Net"))

-- Module
local MapService = {
	Name = script.Name,
	Client = {},

	SelectedMapList = {},
	MapCache = {},
	CurrentMapData = {
		Data = nil,
		Object = nil
	},

	Signals = {
		MapLoaded = Signal.new(),
		MapUnloaded = Signal.new()
	},
	Network = {
		MapLoaded = Net:RemoteEvent("MapLoaded"),
		MapUnloaded = Net:RemoteEvent("MapUnloaded"),
		MapList = Net:RemoteEvent("MapList"),
	},
}

function MapService.Client:GetMapList(Player : Player)
	return MapService.SelectedMapList
end

function MapService.Client:GetMapData(Player : Player)
	return MapService.CurrentMapData.Data
end

function MapService:GenerateMapList(MapCount : number?)
	self.SelectedMapList = {}

	-- Cache'deki tüm harita ID'lerini (isimlerini) al
	local availableMaps = {}
	for mapId, _ in pairs(self.MapCache) do
		table.insert(availableMaps, mapId)
	end

	-- İstenilen sayı, varsayılan 3 veya mevcut harita sayısı kadar sınırla
	local targetCount = MapCount or 3
	targetCount = math.min(targetCount, #availableMaps)

	for i = 1, targetCount do
		local randomIndex = math.random(1, #availableMaps)
		local pickedMapId = availableMaps[randomIndex]
		local mapData = self.MapCache[pickedMapId]

		-- Seçilen harita verilerini listeye ekle (Build hariç, sadece info)
		table.insert(self.SelectedMapList, {
			Id = mapData.Id,
			Name = mapData.Name,
			Image = mapData.Image,
			Description = mapData.Description,
			Authors = mapData.Authors
		})

		-- Aynı haritanın tekrar seçilmemesi için listeden çıkar
		table.remove(availableMaps, randomIndex)
	end

	-- Listeyi clientlara da gönderebiliriz (Opsiyonel ama genelde gereklidir)
	self.Network.MapList:FireAllClients(self.SelectedMapList)

	return self.SelectedMapList
end

function MapService:ResetMapList()
	self.SelectedMapList = {}
	self.Network.MapList:FireAllClients({})
end

function MapService:LoadRandomMap()
	local availableMaps = {}
	for mapId, _ in pairs(self.MapCache) do
		table.insert(availableMaps, mapId)
	end

	if #availableMaps > 0 then
		local randomMapName = availableMaps[math.random(1, #availableMaps)]
		self:LoadMap(randomMapName)
	else
		warn("No maps found in cache to load randomly.")
	end
end

function MapService:LoadMap(MapName : string)
	-- Önce varsa eski haritayı temizle
	self:UnloadMap()

	local mapData = self.MapCache[MapName]

	if not mapData then
		warn("Map not found in cache: " .. tostring(MapName))
		return
	end

	-- Haritayı kopyala ve Workspace'e at
	local newMapObject = mapData.Build:Clone()
	newMapObject.Name = "Map"
	newMapObject.Parent = workspace

	-- Şu anki veriyi güncelle
	self.CurrentMapData.Data = mapData
	self.CurrentMapData.Object = newMapObject

	-- Server içi sinyal
	self.Signals.MapLoaded:Fire(mapData)

	-- Clientlara bildir (Brick count bilgisini mapData içinde zaten hesaplamıştın)
	self.Network.MapLoaded:FireAllClients(mapData)
end

function MapService:UnloadMap()
	-- Harita var mı kontrol et
	if self.CurrentMapData.Object then
		self.CurrentMapData.Object:Destroy()
	end

	self.CurrentMapData.Object = nil
	self.CurrentMapData.Data = nil

	-- Sinyalleri ateşle
	self.Signals.MapUnloaded:Fire()
	self.Network.MapUnloaded:FireAllClients()
end

function MapService:OnStart()
	for _,Map : ModuleScript in ipairs(MapAssets:GetChildren()) do
		if (not Map:IsA("ModuleScript")) then continue end

		local Success, Response = pcall(require, Map)
		if (not Success) then
			warn("Error requiring module: " .. Map.Name .. " - " .. tostring(Response))
			continue
		end

		local Build = Response.Map
		if (not Build) then
			warn("Map module does not have a Map field: " .. Map.Name)
			continue
		end

		-- Counting up bricks for better loading
		local TotalBricks = 0
		for _,Part in ipairs(Build:GetDescendants()) do
			if (Part:IsA("BasePart")) then
				TotalBricks += 1
			end
		end

		-- Adding to cache
		self.MapCache[Map.Name] = {
			Name = Response.Name or Map.Name,
			Id = Map.Name,
			Build = Build,
			TotalBricks = TotalBricks,
			Authors = Response.Authors or {},
			Description = Response.Description or "",
			Image = Response.Image or "",
		}
	end
end

return MapService