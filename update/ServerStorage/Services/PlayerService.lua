-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

-- Variables
local Packages = ReplicatedStorage:WaitForChild("Packages")
local Modules = ServerStorage:WaitForChild("Modules")

local PlayerExecutable = Modules:WaitForChild("PlayerExecutable")

local Promise = require(Packages:WaitForChild("Promise"))
local Signal = require(Packages:WaitForChild("Signal"))
local Net = require(Packages:WaitForChild("Net"))

-- Module
local PlayerService = {
	Name = script.Name,
	Client = {},

	Signals = {
		PlayerAdded = Signal.new(),
		PlayerRemoving = Signal.new()
	},
	LoadedPlayers = {
		--[[
		[Player] = {
			VoteCount = 1,
			Chance = 0,
			RewardMultiplier = 1,
			Role = "", -- Survivor / Killer
		}
		]]
	}
}

function PlayerService.Client:GetPlayerData(Player : Player, TargetPlayer : Player?)
	-- TargetPlayer varsa onu, yoksa isteği gönderen Player'ı baz al
	local playerToLookUp = TargetPlayer or Player

	-- Server tarafındaki tabloya erişip veriyi döndür
	local data = PlayerService.LoadedPlayers[playerToLookUp]
	return data
end

--// BUILT IN FUNCTIONS

function PlayerService:GetWeightedPlayer(Key : string)
	local Values = {}
	local ValueToPlayer = {}
	for Player, PlayerData in pairs(self.LoadedPlayers) do
		local TargetValue = PlayerData[Key]
		if (typeof(TargetValue) ~= "number") then continue end
		
		table.insert(Values, TargetValue)
		ValueToPlayer[TargetValue] = Player
	end
	
	return ValueToPlayer[math.max(unpack(Values))]
end

function PlayerService:GetRole(Player : Player)
	local data = self.LoadedPlayers[Player]
	if data then
		return data.Role
	end
end

function PlayerService:GetData(Player : Player)
	return Promise.new(function(resolve, reject)
		local data = self.LoadedPlayers[Player]

		if data then
			resolve(data)
		else
			reject("Player data not found for " .. Player.Name)
		end
	end)
end

function PlayerService:OnStart()
	local function PlayerAdded(Player : Player)
		local Data = {
			VoteCount = 1,
			Chance = math.random(1, 7),
			RewardMultiplier = 1,
			Role = "",
			-- Can be added by other scripts
		}

		self.LoadedPlayers[Player] = Data
		self.Signals.PlayerAdded:Fire(Player)
	end

	for _,Player : Player in ipairs(Players:GetPlayers()) do
		task.spawn(PlayerAdded, Player)
	end
	Players.PlayerAdded:Connect(PlayerAdded)
	Players.PlayerRemoving:Connect(function(Player : Player)
		self.LoadedPlayers[Player] = nil
		self.Signals.PlayerRemoving:Fire(Player)
	end)
	
	-- Executable
	for _,Module : ModuleScript in ipairs(PlayerExecutable:GetChildren()) do
		if (not Module:IsA("ModuleScript")) then continue end
		
		local Success, Response = pcall(require, Module)
		if (not Success) then
			warn("Error requiring module: " .. Module.Name .. " - " .. tostring(Response))
			continue
		end
		
		if (typeof(Response) == "table") then
			if (typeof(Response.OnPlayerAdded) == "function") then
				self.Signals.PlayerAdded:Connect(function(Player : Player)
					Response:OnPlayerAdded(Player)
				end)
			end
			if (typeof(Response.OnPlayerRemoving) == "function") then
				self.Signals.PlayerRemoving:Connect(function(Player : Player)
					Response:OnPlayerRemoving(Player)
				end)
			end
		end
	end
end

return PlayerService