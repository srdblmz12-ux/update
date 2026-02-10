-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Variables
local Packages = ReplicatedStorage:WaitForChild("Packages")

local Modules = ServerStorage:WaitForChild("Modules")
local Services = ServerStorage:WaitForChild("Services")

local MurdererSkills = Modules:WaitForChild("MurdererSkills"):WaitForChild("Skills")
local SurvivorSkills = Modules:WaitForChild("SurvivorSkills")

local Net = require(Packages:WaitForChild("Net"))

local DataService = require(Services:WaitForChild("DataService"))

-- Module
local PerkService = {
	Name = script.Name,
	Client = {},
	Network = {
		PerkList = Net:RemoteEvent("SkillList"),
	},
	SelectedPerks = {},
	CachedPerks = {
		MurdererPerks = {},
		SurvivorPerks = {}
	}
}

function PerkService.Client:GetPerks(Player : Player)
	return PerkService:GetPerks()
end

function PerkService.Client:SelectPerk(Player : Player, PerkName : string)
	-- Seçilen perk o tur için geçerli listede var mı kontrol et
	local foundPerk = nil
	for _, perkData in ipairs(PerkService.SelectedPerks) do
		if perkData.Name == PerkName then
			foundPerk = perkData
			break
		end
	end

	if foundPerk then
		-- Perk bulundu, oyuncuya ver
		PerkService:GiveSurvivorPerk(Player, PerkName)
		return true, "Selected perk"
	else
		-- Perk listede yok veya geçersiz
		return false, "Perk doesn't exits in backend. Sorry!"
	end
end

function PerkService:GetPerks() : {string}
	return self.SelectedPerks
end

function PerkService:ResetPerks()
	self.SelectedPerks = {}
	self.Network.PerkList:FireAllClients({})
end

function PerkService:GeneratePerks(PerkCount : number?)
	self.SelectedPerks = {}

	-- İstenen sayıyı belirle (Varsayılan: 3)
	-- Eğer sayı verilmemişse veya 0 ve altındaysa 3 olarak ayarla
	local targetCount = PerkCount or 3
	if targetCount <= 0 then
		targetCount = 3
	end

	-- Cache'deki tüm survivor perklerini geçici bir listeye al
	local availablePerks = {}
	for _, api in pairs(self.CachedPerks.SurvivorPerks) do
		table.insert(availablePerks, api)
	end

	-- İstenen sayı ile mevcut perk sayısını kıyasla (Hata almamak için min kullanıyoruz)
	local amountToPick = math.min(targetCount, #availablePerks)

	for i = 1, amountToPick do
		local randomIndex = math.random(1, #availablePerks)
		local pickedPerkAPI = availablePerks[randomIndex]

		-- Seçileni listeye ekle
		table.insert(self.SelectedPerks, {
			Name = pickedPerkAPI.Name,
			Description = pickedPerkAPI.Description,
			Image = pickedPerkAPI.Image or "" -- Image yoksa boş string
		})

		-- Aynı perkin tekrar seçilmemesi için listeden çıkar
		table.remove(availablePerks, randomIndex)
	end

	-- Clientlara gönder
	self.Network.PerkList:FireAllClients(self.SelectedPerks)
	
	return self.SelectedPerks
end

function PerkService:GiveRandomPerk(Player : Player)
	-- Eğer hiç perk seçilmemişse (boşsa) işlem yapma
	if #self.SelectedPerks == 0 then return end

	-- SelectedPerks listesinden rastgele bir tane seç
	local randomPerkData = self.SelectedPerks[math.random(1, #self.SelectedPerks)]

	-- Seçilen perki oyuncuya ver
	self:GiveSurvivorPerk(Player, randomPerkData.Name)
end

function PerkService:GivePerk(Player : Player, API : {OnActivate : (Player, Tool) -> ()}) : Tool
	if not API or not API.Name then return end

	-- Tool oluştur
	local tool = Instance.new("Tool")
	tool.Name = API.Name
	tool.RequiresHandle = false -- Handle gerekmiyor
	tool.CanBeDropped = false

	-- Activate olayı
	tool.Activated:Connect(function()
		if API.OnActivate then
			-- Güvenli çalıştırma (pcall)
			local success, err = pcall(function()
				API.OnActivate(Player, tool)
			end)

			if not success then
				warn(`Error activating perk {tool.Name}: {err}`)
			end
		end
	end)

	tool.Parent = Player.Backpack
	return tool
end

function PerkService:GiveSurvivorPerk(Player : Player, PerkName : string)
	local api = self.CachedPerks.SurvivorPerks[PerkName]

	if api then
		self:GivePerk(Player, api)
	else
		warn(`Survivor perk not found in cache: {PerkName}`)
	end
end

function PerkService:GiveMurdererPerk(Player : Player)
	DataService:GetProfile(Player):andThen(function(Profile)
		local Data = Profile.Data
		local Equippeds = Data.Equippeds
		local KillerSkillName = Equippeds.KillerSkill
		if not (KillerSkillName and KillerSkillName ~= "") then return end

		local api = self.CachedPerks.MurdererPerks[KillerSkillName]
		if api then
			self:GivePerk(Player, api)
		else
			warn(`Murderer perk not found in cache: {KillerSkillName}`)
		end
	end):catch(function(err)
		warn("Failed to load profile for murderer perk: " .. tostring(err))
	end)
end

function PerkService:OnStart()
	local function CacheSkill(Skill : ModuleScript)
		if (not Skill:IsA("ModuleScript")) then return end

		local Success, Response = pcall(require, Skill)
		if (Success) then
			return Response
		else
			warn(`Skill {Skill:GetFullName()} failed to required: {Response}`)
			return
		end
	end

	for _,MurdererSkill in ipairs(MurdererSkills:GetChildren()) do
		local API = CacheSkill(MurdererSkill)
		if (not API) then continue end

		self.CachedPerks.MurdererPerks[MurdererSkill.Name] = API
	end
	for _,SurvivorSkill in ipairs(SurvivorSkills:GetChildren()) do
		local API = CacheSkill(SurvivorSkill)
		if (not API) then continue end

		self.CachedPerks.SurvivorPerks[SurvivorSkill.Name] = API
	end
end

return PerkService