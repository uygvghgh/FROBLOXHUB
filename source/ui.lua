local OrionLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/uygvghgh/FROBLOXHUB/refs/heads/main/source/lib.lua"))()

local userInput = game:GetService("UserInputService")
local coreGui = game:GetService("CoreGui")

local ui = {}

function ui.createWindow(options)
	options = options or {}
	local windowName = options.name or "CodeBrainrot"
	if options.version and options.version ~= "" then
		windowName = windowName .. " " .. tostring(options.version)
	end

	local orionWindow = OrionLib:MakeWindow({
		Name = windowName,
		HidePremium = true,
		SaveConfig = false,
		IntroEnabled = false,
	})

	local wrapper = {
		_window = orionWindow,
		main = nil,
	}

	task.defer(function()
		local orionGui = coreGui:FindFirstChild("Orion")
		if orionGui then
			for _, child in ipairs(orionGui:GetChildren()) do
				if child:IsA("Frame") and child.AbsoluteSize.X > 300 then
					wrapper.main = child
					break
				end
			end
		end
	end)

	if options.toggleKey then
		userInput.InputBegan:Connect(function(input, gameProcessed)
			if not gameProcessed and input.KeyCode == options.toggleKey then
				local orionGui = coreGui:FindFirstChild("Orion")
				if orionGui then
					orionGui.Enabled = not orionGui.Enabled
				end
			end
		end)
	end

	function wrapper:notify(text)
		OrionLib:MakeNotification({
			Name = options.name or "CodeBrainrot",
			Content = tostring(text),
			Image = "rbxassetid://4483345998",
			Time = 4,
		})
	end

	function wrapper:addTab(tabName)
		local orionTab = orionWindow:MakeTab({
			Name = tabName,
			Icon = "rbxassetid://4483345998",
			PremiumOnly = false,
		})

		local tabWrapper = {
			_target = orionTab,
		}

		function tabWrapper:section(sectionName)
			self._target = orionTab:AddSection({
				Name = tostring(sectionName),
			})
			return self._target
		end

		function tabWrapper:label(text)
			return self._target:AddLabel(tostring(text))
		end

		function tabWrapper:entry(title, subtitle)
			local display = tostring(title)
			if subtitle and subtitle ~= "" then
				display = display .. " — " .. tostring(subtitle)
			end
			return self._target:AddLabel(display)
		end

		function tabWrapper:toggle(cfg)
			return self._target:AddToggle({
				Name = cfg.name or "Toggle",
				Default = cfg.default or false,
				Callback = function(value)
					if cfg.callback then
						cfg.callback(value)
					end
				end,
			})
		end

		function tabWrapper:slider(cfg)
			return self._target:AddSlider({
				Name = cfg.name or "Slider",
				Min = cfg.min or 0,
				Max = cfg.max or 100,
				Default = cfg.default or cfg.min or 0,
				Color = Color3.fromRGB(255, 255, 255),
				Increment = cfg.increment or 1,
				ValueName = cfg.suffix or "",
				Callback = function(value)
					if cfg.callback then
						cfg.callback(value)
					end
				end,
			})
		end

		function tabWrapper:button(cfg)
			return self._target:AddButton({
				Name = cfg.name or "Button",
				Callback = function()
					if cfg.callback then
						cfg.callback()
					end
				end,
			})
		end

		return tabWrapper
	end

	function wrapper:init()
		OrionLib:Init()
	end

	return wrapper
end

return ui
