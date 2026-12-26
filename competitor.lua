if not LPH_OBFUSCATED then
    loadstring([[function LPH_NO_VIRTUALIZE(f) return f end]])()
end


do

do
	local previous = getgenv().Library

	if type(previous) == 'table' and (previous._WXHUB or previous.Directory == 'Eteritum') then
		if type(previous.Unload) == 'function' then
			pcall(previous.Unload, previous)
		elseif type(previous.Exit) == 'function' then
			pcall(previous.Exit, previous)
		end
	end
end



local ObsidianLibrary

do
	if setthreadidentity then
		pcall(setthreadidentity, 8)
	end

	local DIR = 'zaml/obsidian'
	local PATH = DIR .. '/Library.lua'
	-- 国内网络优先走 jsDelivr，避免 GitHub/GitLab 依次超时拖慢首次启动。
	local URLS = {
		'https://cdn.jsdelivr.net/gh/aristooey/Obsidian@main/Library.lua',
		'https://fastly.jsdelivr.net/gh/aristooey/Obsidian@main/Library.lua',
		'https://raw.githubusercontent.com/aristooey/Obsidian/refs/heads/main/Library.lua',
		'https://gitlab.com/aristooey/Obsidian/-/raw/main/Library.lua',
	}

	-- 本地兜底：如果 TSB 脚本跑过一次，Obsidian 已经缓存过，可以直接复用
	local PATHS = {
		PATH,
		'Revenant/obsidian/Library.lua',
		'Obsidian/Library.lua',
	}

	local source

	pcall(function()
		if isfolder and makefolder then
			if not isfolder'zaml' then
				makefolder'zaml'
			end
			if not isfolder(DIR) then
				makefolder(DIR)
			end
		end
	end)

	if isfile then
		for _, path in ipairs(PATHS) do
			if not source and isfile(path) then
				local ok, body = pcall(readfile, path)

				if ok and type(body) == 'string' and #body > 10000 then
					source = body

					if path ~= PATH then
						pcall(writefile, PATH, body)
					end
				end
			end
		end
	end

	if not source then
		for _, url in ipairs(URLS) do
			local ok, body = pcall(function()
				return game:HttpGet(url)
			end)

			if ok and type(body) == 'string' and #body > 10000 then
				source = body
				pcall(writefile, PATH, body)

				break
			end
		end
	end

	if not source then
		error'[YZ] 未能加载 Obsidian 界面库：请检查网络，或把 Library.lua 放到 zaml/obsidian/'
	end

	-- Obsidian 自带的英文界面文案（搜索框 / 手机悬浮按钮 / 颜色菜单等）
	-- 在载入前统一替换成中文，不改缓存文件，避免影响共用同一份库的其他脚本。
	local function LocalizeLibrary(text)
		local replacements = {
			{'PlaceholderText = "Search...",', 'PlaceholderText = "搜索...",'},
			{'PlaceholderText = "Search",', 'PlaceholderText = "搜索",'},
			{'PlaceholderText = "Key",', 'PlaceholderText = "按键",'},
			{'Text = Mode,', 'Text = ({ Always = "始终", Toggle = "开关", Hold = "按住", Press = "按下" })[Mode] or Mode,'},
			{'Library:AddDraggableButton("Toggle", function()', 'Library:AddDraggableButton("开关", function()'},
			{'Library:AddDraggableButton("Lock", function(self)', 'Library:AddDraggableButton("锁定", function(self)'},
			{'self:SetText(Library.CantDragForced and "Unlock" or "Lock")', 'self:SetText(Library.CantDragForced and "解锁" or "锁定")'},
			{'Text = "Remove",', 'Text = "移除",'},
			{'Text = "Copy color",', 'Text = "复制颜色",'},
			{'Text = "Paste color",', 'Text = "粘贴颜色",'},
			{'CopyColorButton.Text = "Copied color"', 'CopyColorButton.Text = "已复制颜色"'},
			{'PasteColorButton.Text = "Nothing to paste"', 'PasteColorButton.Text = "没有可粘贴的颜色"'},
			{'PasteColorButton.Text = "Pasted color"', 'PasteColorButton.Text = "已粘贴颜色"'},
			{'Text = "Join Server",', 'Text = "加入服务器",'},
			{'Text = "Execute",', 'Text = "执行",'},
			{'Text = "Error Message",', 'Text = "错误信息",'},
			{'Text = "Error",', 'Text = "错误",'},
		}
		local missing = {}

		for _, pair in ipairs(replacements) do
			local pattern = pair[1]:gsub('([^%w])', '%%%1')
			local count

			text, count = text:gsub(pattern, function()
				return pair[2]
			end)

			if count == 0 then
				missing[#missing + 1] = pair[1]
			end
		end

		if #missing > 0 and warn then
			warn('[YZ] Obsidian 文案汉化未匹配：' .. table.concat(missing, ' | '))
		end

		return text
	end

	source = LocalizeLibrary(source)

	local chunk, loadError = loadstring(source, '=obsidian')

	if not chunk then
		error('[YZ] Obsidian 解析失败：' .. tostring(loadError))
	end

	local ok, library = pcall(chunk)

	if not (ok and type(library) == 'table') then
		error('[YZ] Obsidian 初始化失败：' .. tostring(library))
	end

	ObsidianLibrary = library
end

--==== 界面：Obsidian（YZ HUB 同款外观）====--
-- 原菜单基于 WindUI；这里换成 TSB 使用的 Obsidian 库重绘：
-- 窗口 / 标签页 / 左右分组 / 控件全部由 Obsidian 渲染，
-- 但保留原来的调用写法（Tab / Toggle / Slider / Dropdown ...），
-- 设置键（Flag）、回调、按键绑定、配置读写一律沿用原逻辑。
local ac
local ObsidianUI = {}

do
	local Lib = ObsidianLibrary
	local HttpService = game:GetService'HttpService'

	local Folder = 'wxnb/wxhub'
	local ConfigFolder = Folder .. '/config'

	------------------------------------------------------------------
	-- 通用工具
	------------------------------------------------------------------
	local function EnsureFolder(path)
		if not (isfolder and makefolder) then
			return false
		end

		return (pcall(function()
			local built = ''

			for part in tostring(path):gmatch('[^/]+') do
				built = (built == '' and part) or (built .. ('/' .. part))

				if not isfolder(built) then
					makefolder(built)
				end
			end
		end))
	end

	local function ToColor(hex, fallback)
		if type(hex) ~= 'string' then
			return fallback
		end

		local ok, color = pcall(Color3.fromHex, hex)

		return (ok and typeof(color) == 'Color3') and color or fallback
	end

	local function DecimalsOf(value)
		local text = (string.format('%.4f', tonumber(value) or 0):gsub('0+$', ''))
		local decimals = text:match('%.(%d+)$')

		return decimals and #decimals or 0
	end

	local UniqueIndex = 0

	local function NextIndex(prefix)
		UniqueIndex = UniqueIndex + 1

		return tostring(prefix or 'WX') .. '_' .. UniqueIndex
	end

	------------------------------------------------------------------
	-- 主题：原 WindUI 调色板 → Obsidian Scheme
	------------------------------------------------------------------
	local DefaultPalette = {
		name = '默认',
		bg = {'#0F0F0F', '#0F0F0F'},
		panel = {'#191919', '#191919'},
		accent = {'#7D55FF', '#7D55FF'},
		text = '#FFFFFF',
		muted = '#A3A3A3',
		icon = '#FFFFFF',
		element = '#282828',
		hover = '#1F1F1F',
	}

	local PaletteList = {
        {
            name = 'Pink',
            bg = {
                '#1A0A14',
                '#2B0D22',
            },
            panel = {
                '#1F0C19',
                '#2A1024',
            },
            accent = {
                '#F472B6',
                '#DB2777',
            },
            text = '#FFEAF5',
            muted = '#C98BAE',
            icon = '#F9A8D4',
            element = '#2A1222',
            hover = '#3A1830',
        },
        {
            name = 'Yellow',
            bg = {
                '#15120A',
                '#221A06',
            },
            panel = {
                '#1A160B',
                '#241D0A',
            },
            accent = {
                '#FACC15',
                '#CA8A04',
            },
            text = '#FFF9E0',
            muted = '#C9B77A',
            icon = '#FDE68A',
            element = '#262011',
            hover = '#332B16',
        },
        {
            name = 'White',
            bg = {
                '#FAFAFA',
                '#E9E9EE',
            },
            panel = {
                '#FFFFFF',
                '#F4F4F5',
            },
            accent = {
                '#27272A',
                '#71717A',
            },
            text = '#09090B',
            muted = '#71717A',
            icon = '#3F3F46',
            element = '#FFFFFF',
            hover = '#F1F1F3',
            light = true,
        },
        {
            name = 'Black',
            bg = {
                '#000000',
                '#0A0A0A',
            },
            panel = {
                '#050505',
                '#0D0D0D',
            },
            accent = {
                '#FFFFFF',
                '#71717A',
            },
            text = '#FFFFFF',
            muted = '#8A8A8A',
            icon = '#D4D4D8',
            element = '#111111',
            hover = '#1C1C1C',
        },
        {
            name = 'Orange',
            bg = {
                '#170C05',
                '#261206',
            },
            panel = {
                '#1C0F07',
                '#26150A',
            },
            accent = {
                '#FB923C',
                '#EA580C',
            },
            text = '#FFF1E6',
            muted = '#C9977A',
            icon = '#FDBA74',
            element = '#28170C',
            hover = '#361F11',
        },
        {
            name = 'Lime',
            bg = {
                '#0A1306',
                '#122008',
            },
            panel = {
                '#0D1709',
                '#13210B',
            },
            accent = {
                '#A3E635',
                '#16A34A',
            },
            text = '#F1FFE6',
            muted = '#9DBB82',
            icon = '#BEF264',
            element = '#16220F',
            hover = '#1F2E15',
        },
        {
            name = 'Cyan',
            bg = {
                '#051317',
                '#072029',
            },
            panel = {
                '#07171C',
                '#0A2029',
            },
            accent = {
                '#22D3EE',
                '#0891B2',
            },
            text = '#E6FCFF',
            muted = '#7FB3BF',
            icon = '#67E8F9',
            element = '#0E222A',
            hover = '#142E38',
        },
        {
            name = 'Ocean',
            bg = {
                '#050B1A',
                '#0A1733',
            },
            panel = {
                '#08101F',
                '#0C1730',
            },
            accent = {
                '#60A5FA',
                '#2563EB',
            },
            text = '#E8F0FF',
            muted = '#8497C9',
            icon = '#93C5FD',
            element = '#101B33',
            hover = '#172545',
        },
        {
            name = 'Grape',
            bg = {
                '#0F0719',
                '#1C0D33',
            },
            panel = {
                '#130A1F',
                '#1B0F2E',
            },
            accent = {
                '#C084FC',
                '#7C3AED',
            },
            text = '#F5EDFF',
            muted = '#A68CC9',
            icon = '#D8B4FE',
            element = '#1D1230',
            hover = '#281A42',
        },
        {
            name = 'Mint',
            bg = {
                '#06130E',
                '#0A2019',
            },
            panel = {
                '#081711',
                '#0B2018',
            },
            accent = {
                '#6EE7B7',
                '#10B981',
            },
            text = '#E9FFF6',
            muted = '#86BFA8',
            icon = '#A7F3D0',
            element = '#0F2219',
            hover = '#152E23',
        },
        {
            name = 'Lavender',
            bg = {
                '#0F0C1A',
                '#1A1530',
            },
            panel = {
                '#131020',
                '#1A162D',
            },
            accent = {
                '#DDD6FE',
                '#A78BFA',
            },
            text = '#F4F1FF',
            muted = '#A59CC9',
            icon = '#C4B5FD',
            element = '#1C1830',
            hover = '#262040',
        },
        {
            name = 'Sunset',
            bg = {
                '#170812',
                '#260A14',
            },
            panel = {
                '#1B0B14',
                '#240D18',
            },
            accent = {
                '#FB923C',
                '#EC4899',
            },
            text = '#FFEFEA',
            muted = '#C98E9A',
            icon = '#FDA4AF',
            element = '#2A1220',
            hover = '#38182A',
        },
        {
            name = 'Synthwave',
            bg = {
                '#12061F',
                '#07142A',
            },
            panel = {
                '#150A24',
                '#0B1530',
            },
            accent = {
                '#FF2BD6',
                '#22D3EE',
            },
            text = '#F9EDFF',
            muted = '#A38CC9',
            icon = '#F0ABFC',
            element = '#1E1233',
            hover = '#2A1A45',
        },
        {
            name = 'Ice',
            bg = {
                '#08111A',
                '#0E1B29',
            },
            panel = {
                '#0B141F',
                '#101C2A',
            },
            accent = {
                '#E0F2FE',
                '#38BDF8',
            },
            text = '#F0F9FF',
            muted = '#8FB0C9',
            icon = '#BAE6FD',
            element = '#13202E',
            hover = '#1B2C3D',
        },
	}

	local ThemeData, ThemeOrder = {}, {}
	local ThemeHooks = {}
	local CurrentTheme = '默认'

	local function ApplyTheme(name)
		local palette = ThemeData[name]

		if not palette then
			return false
		end

		Lib.Scheme.BackgroundColor = ToColor(palette.bg and palette.bg[1], Lib.Scheme.BackgroundColor)
		Lib.Scheme.MainColor = ToColor(palette.panel and palette.panel[1], Lib.Scheme.MainColor)
		Lib.Scheme.AccentColor = ToColor(palette.accent and palette.accent[1], Lib.Scheme.AccentColor)
		Lib.Scheme.OutlineColor = ToColor(palette.element, Lib.Scheme.OutlineColor)
		Lib.Scheme.FontColor = ToColor(palette.text, Lib.Scheme.FontColor)
		Lib.IsLightTheme = palette.light == true

		if Lib.UpdateColorsUsingRegistry then
			pcall(function()
				Lib:UpdateColorsUsingRegistry()
			end)
		end

		CurrentTheme = name

		for _, hook in ipairs(ThemeHooks) do
			pcall(hook, name, palette)
		end

		return true
	end

	do
		for _, palette in ipairs(PaletteList) do
			if type(palette) == 'table' and type(palette.name) == 'string' then
				if not ThemeData[palette.name] then
					ThemeOrder[#ThemeOrder + 1] = palette.name
				end

				ThemeData[palette.name] = palette
			end
		end

		if not ThemeData[DefaultPalette.name] then
			table.insert(ThemeOrder, 1, DefaultPalette.name)
		end

		ThemeData[DefaultPalette.name] = DefaultPalette
	end

	------------------------------------------------------------------
	-- 设置键注册表（供配置读写 / 配置字符串使用）
	------------------------------------------------------------------
	local SharedFlags = {}

	local function RegisterFlag(flag, element)
		if type(flag) ~= 'string' or flag == '' then
			return
		end

		SharedFlags[flag] = element
	end

	------------------------------------------------------------------
	-- 配置读写：沿用 WindUI 的 JSON 结构，旧配置可以直接读
	--   { __version = 1, __elements = { 键 = { __type = 'Toggle', value = ... } }, __custom = { ... } }
	------------------------------------------------------------------
	local Parser = {}

	Parser.Toggle = {
		Save = function(element)
			return {__type = 'Toggle', value = element.Value == true}
		end,
		Load = function(element, data)
			element:Set(data.value == true)
		end,
	}

	Parser.Slider = {
		Save = function(element)
			return {__type = 'Slider', value = tonumber(element.Value and element.Value.Default) or 0}
		end,
		Load = function(element, data)
			local value = tonumber(data.value)

			if value then
				element:Set(value)
			end
		end,
	}

	Parser.Dropdown = {
		Save = function(element)
			return {__type = 'Dropdown', value = element.Value}
		end,
		Load = function(element, data)
			if data.value ~= nil then
				element:Set(data.value)
			end
		end,
	}

	Parser.Colorpicker = {
		Save = function(element)
			local color = element.Default

			return {
				__type = 'Colorpicker',
				value = typeof(color) == 'Color3' and (color:ToHex()) or 'FFFFFF',
				transparency = tonumber(element.Transparency) or 0,
			}
		end,
		Load = function(element, data)
			element:Set(data.value, data.transparency)
		end,
	}

	Parser.Input = {
		Save = function(element)
			return {__type = 'Input', value = tostring(element.Value or '')}
		end,
		Load = function(element, data)
			element:Set(data.value)
		end,
	}

	Parser.Keybind = {
		Save = function(element)
			return {__type = 'Keybind', value = tostring(element.Value or 'None')}
		end,
		Load = function(element, data)
			element:Set(data.value)
		end,
	}

	local Configs = {}
	local CurrentConfig

	local Config = {}
	Config.__index = Config

	function Config:Set(key, value)
		if type(key) ~= 'string' then
			return
		end

		self.CustomData[key] = value
	end

	function Config:Get(key)
		if type(key) ~= 'string' then
			return nil
		end

		return self.CustomData[key]
	end

	function Config:Register(flag, element)
		RegisterFlag(flag, element)
	end

	function Config:SetAsCurrent()
		CurrentConfig = self
	end

	function Config:Save()
		if not (writefile and HttpService) then
			return false
		end

		local data = {
			__version = 1,
			__elements = {},
			__custom = self.CustomData,
		}

		for flag, element in pairs(SharedFlags) do
			local parser = Parser[element.__type]

			if parser then
				local ok, saved = pcall(parser.Save, element)

				if ok and type(saved) == 'table' then
					data.__elements[flag] = saved
				end
			end
		end

		local ok, body = pcall(function()
			return HttpService:JSONEncode(data)
		end)

		if not ok or type(body) ~= 'string' then
			return false
		end

		EnsureFolder(ConfigFolder)

		return (pcall(writefile, self.Path, body))
	end

	function Config:Delete()
		if delfile then
			pcall(delfile, self.Path)
		elseif os and os.remove then
			pcall(os.remove, self.Path)
		end

		Configs[self.Name] = nil

		return true
	end

	local function OpenConfig(name)
		name = tostring(name or 'Zamlblox'):gsub('^%s+', ''):gsub('%s+$', '')

		if name == '' then
			name = 'Zamlblox'
		end
		if Configs[name] then
			return Configs[name]
		end

		local config = setmetatable({
			Name = name,
			Path = ConfigFolder .. '/' .. name .. '.json',
			Elements = SharedFlags,
			CustomData = {},
		}, Config)

		Configs[name] = config

		if isfile and isfile(config.Path) then
			local ok, body = pcall(readfile, config.Path)

			if ok and type(body) == 'string' then
				local decoded, data = pcall(function()
					return HttpService:JSONDecode(body)
				end)

				if decoded and type(data) == 'table' and type(data.__custom) == 'table' then
					config.CustomData = data.__custom
				end
			end
		end

		return config
	end

	local ConfigManager = {
		Parser = Parser,
	}

	function ConfigManager:CreateConfig(name)
		return OpenConfig(name)
	end

	function ConfigManager:GetConfig(name)
		if type(name) ~= 'string' or name == '' then
			return nil
		end

		return Configs[name]
	end

	function ConfigManager:AllConfigs()
		local list = {}

		if listfiles and isfolder and isfolder(ConfigFolder) then
			local ok, files = pcall(listfiles, ConfigFolder)

			if ok and type(files) == 'table' then
				for _, file in ipairs(files) do
					local name = tostring(file):match'([^/\\]+)%.json$'

					if name and name ~= '' then
						list[#list + 1] = name
					end
				end
			end
		end

		if #list == 0 then
			for name in pairs(Configs) do
				list[#list + 1] = name
			end
		end

		return list
	end

	------------------------------------------------------------------
	-- 控件公共逻辑
	------------------------------------------------------------------
	local function Snapshot(container)
		local map = {}

		for _, child in ipairs(container:GetChildren()) do
			map[child] = true
		end

		return map
	end

	local function FindNewFrame(container, before)
		for _, child in ipairs(container:GetChildren()) do
			if not before[child] and child:IsA'GuiObject' then
				return child
			end
		end

		return nil
	end

	local function ProxyFrame()
		local frame = Instance.new'Frame'

		frame.Name = 'WXProxy'
		frame.Size = UDim2.fromOffset(1, 1)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Visible = false

		if Lib.ScreenGui then
			pcall(function()
				frame.Parent = Lib.ScreenGui
			end)
		end

		return frame
	end

	local ElementWeights = {
		Toggle = 1,
		Button = 1,
		Colorpicker = 1,
		Keybind = 1.2,
		Input = 1.4,
		Dropdown = 1.2,
		Slider = 1.4,
	}

	local function Finish(element, tab, layerInfo)
		if not (typeof(element.ElementFrame) == 'Instance') then
			element.ElementFrame = ProxyFrame()
		end

		if typeof(element.Default) ~= 'Color3' and element.__type == 'Colorpicker' then
			element.Default = Color3.new(1, 1, 1)
		end

		RegisterFlag(element.Flag, element)

		if tab then
			tab:Weigh(ElementWeights[element.__type] or 1)
		end

		if layerInfo then
			element.Layer = layerInfo
		end

		return element
	end

	------------------------------------------------------------------
	-- 各类控件
	------------------------------------------------------------------
	local function AddToggle(box, info, tab)
		local callback = info.Callback
		local element = {
			__type = 'Toggle',
			Title = info.Title,
			Flag = info.Flag,
			Value = info.Value == true,
		}

		local before = Snapshot(box.Container)
		local object
		local ok, err = pcall(function()
			object = box:AddToggle(NextIndex(info.Flag or 'Tog'), {
				Text = tostring(info.Title or '开关'),
				Default = element.Value,
				Tooltip = info.Desc,
				Callback = function(state)
					element.Value = state == true

					if callback then
						callback(element.Value)
					end
				end,
			})
		end)

		if not ok or not object then
			warn('[YZ] 开关创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = object
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, value)
				element.Value = value == true

				pcall(function()
					object:SetValue(element.Value)
				end)
			end
			element.Get = function()
				return element.Value
			end
			element.Destroy = function()
				pcall(function()
					object:Destroy()
				end)
			end
		end

		return Finish(element, tab)
	end

	local function AddSlider(box, info, tab)
		local callback = info.Callback
		local value = type(info.Value) == 'table' and info.Value or {}
		local min = tonumber(value.Min or info.Min) or 0
		local max = tonumber(value.Max or info.Max) or 100
		local default = tonumber(value.Default or info.Default) or min
		local step = tonumber(info.Step)
		local rounding = step and DecimalsOf(step) or math.max(DecimalsOf(min), DecimalsOf(default))

		if rounding > 4 then
			rounding = 4
		end

		local element = {
			__type = 'Slider',
			Title = info.Title,
			Flag = info.Flag,
			Value = {
				Min = min,
				Max = max,
				Default = default,
			},
		}

		local before = Snapshot(box.Container)
		local object
		local ok, err = pcall(function()
			object = box:AddSlider(NextIndex(info.Flag or 'Sld'), {
				Text = tostring(info.Title or '滑块'),
				Default = default,
				Min = min,
				Max = max,
				Rounding = rounding,
				Prefix = info.Prefix or '',
				Suffix = info.Suffix or '',
				Tooltip = info.Desc,
				Callback = function(newValue)
					newValue = tonumber(newValue) or default

					element.Value.Default = newValue

					if callback then
						callback(newValue)
					end
				end,
			})
		end)

		if not ok or not object then
			warn('[YZ] 滑块创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = object
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, newValue)
				newValue = tonumber(newValue) or default

				element.Value.Default = newValue

				pcall(function()
					object:SetValue(newValue)
				end)
			end
			element.Get = function()
				return element.Value.Default
			end
			element.Destroy = function()
				pcall(function()
					object:Destroy()
				end)
			end
		end

		return Finish(element, tab)
	end

	-- 下拉框显示文本：内部值保持英文（回调 / 配置仍按原值判断），
	-- 只在界面上显示中文，避免出现「Head / Body / Toggle」这类没翻译的选项。
	local DropdownText = {
		['瞄准部位'] = {
			['Head'] = '头部',
			['HumanoidRootPart'] = '躯干',
			['Closest to Crosshair'] = '准星最近',
			['Random'] = '随机',
		},
		['命中框'] = {
			['Head'] = '头部',
			['Body'] = '身体',
			['Multipoint'] = '多点',
			['Full Body'] = '全身',
		},
		['目标选择'] = {
			['Distance'] = '距离',
			['Crosshair'] = '准星',
			['Lowest HP'] = '最低血量',
		},
		['偏航基准'] = {
			['View'] = '视角',
			['At Targets'] = '目标位置',
		},
		['偏航'] = {
			['Backwards'] = '后仰',
			['Sideways'] = '侧偏',
			['Spin'] = '旋转',
			['Jitter'] = '抖动',
		},
		['俯仰'] = {
			['None'] = '无',
			['Down'] = '下',
			['Up'] = '上',
			['Jitter'] = '抖动',
		},
		['颜色模式'] = {
			['Enemy / Teammate'] = '敌我区分',
			['Team Side'] = '阵营',
			['Player Color'] = '玩家颜色',
		},
		['透视模式'] = {
			['Glow'] = '发光',
			['Outline'] = '描边',
			['Solid'] = '实心',
			['Pulse'] = '脉冲',
			['Rainbow'] = '彩虹',
			['Health'] = '血量',
		},
		['方框样式'] = {
			['Corner'] = '四角',
			['Full'] = '完整',
		},
		['吸附线起点'] = {
			['Bottom'] = '底部',
			['Center'] = '中部',
			['Top'] = '顶部',
		},
		['身体朝向跟随'] = {
			['Camera'] = '相机',
			['Sent Angles'] = '发送角度',
		},
		['开镜准线'] = {
			['Line'] = '线框',
			['Gradient'] = '渐变',
		},
		['透视材质'] = {
			['ForceField'] = '力场',
			['Neon'] = '霓虹',
			['Glass'] = '玻璃',
			['Flat'] = '平面',
		},
		['替换对象'] = {
			['Self'] = '自己',
			['Enemies'] = '敌人',
			['Teammates'] = '队友',
			['Everyone'] = '所有人',
		},
		['角色模型'] = {
			['Anarchist'] = '无政府主义者',
			['IDF'] = '以军',
			['Roblox Avatar'] = 'Roblox 头像',
			['Custom Model'] = '自定义模型',
		},
		['命中标记位置'] = {
			['Crosshair'] = '准星',
			['Where It Landed'] = '命中位置',
			['Both'] = '两者',
		},
		['命中标记动画'] = {
			['Fade'] = '淡出',
			['Expand'] = '扩散',
			['Shrink'] = '收缩',
			['Spin'] = '旋转',
		},
		['命中标记形状'] = {
			['X'] = '叉形',
			['Plus'] = '十字',
			['Square'] = '方形',
			['Circle'] = '圆形',
		},
		['轨迹样式'] = {
			['Line'] = '直线',
			['Beam'] = '光束',
			['Lightning'] = '闪电',
			['Laser'] = '激光柱',
		},
		['轨迹起点'] = {
			['Gun'] = '枪口',
			['Eye'] = '眼睛',
		},
		['侧移模式'] = {
			['Rage'] = 'rage',
			['Legit'] = '低调',
		},
		['天空盒类型'] = {
			['Galaxy'] = '银河',
			['Pink Sky'] = '粉色天空',
			['Sunset'] = '日落',
			['Night'] = '夜晚',
			['Evening'] = '黄昏',
			['Custom'] = '自定义',
		},
		['雾'] = {
			['Default'] = '默认',
			['None'] = '无',
			['Custom'] = '自定义',
		},
		['天气'] = {
			['Off'] = '关闭',
			['Snow'] = '雪',
			['Rain'] = '雨',
		},
		['手套类型'] = {
			['Default'] = '默认',
			['CT Glove'] = 'CT 手套',
			['T Glove'] = 'T 手套',
			['Sports Gloves'] = '运动手套',
			['Operator Gloves'] = '特工手套',
			['Driver Gloves'] = '驾驶手套',
			['Hand Wraps'] = '手部缠带',
		},
		['手套皮肤'] = {
			['Stock'] = '原版',
		},
		['主题'] = {
			['Pink'] = '粉色',
			['Yellow'] = '黄色',
			['White'] = '白色',
			['Black'] = '黑色',
			['Orange'] = '橙色',
			['Lime'] = '青柠',
			['Cyan'] = '青色',
			['Ocean'] = '海洋',
			['Grape'] = '葡萄',
			['Mint'] = '薄荷',
			['Lavender'] = '薰衣草',
			['Sunset'] = '日落',
			['Synthwave'] = '合成波',
			['Ice'] = '冰蓝',
			['默认'] = '默认',
		},
	}

	local function DropdownDisplay(labels, value)
		if type(value) == 'table' then
			local list = {}
			local isArray = true

			for key in pairs(value) do
				if type(key) ~= 'number' then
					isArray = false
					break
				end
			end

			if isArray then
				for index, item in ipairs(value) do
					list[index] = labels and labels[item] or item
				end
			else
				for key, active in pairs(value) do
					if active then
						list[#list + 1] = labels and labels[key] or key
					end
				end
			end

			return list
		end

		return labels and labels[value] or value
	end

	local function DropdownCanonical(reverse, labels, value)
		if type(value) == 'table' then
			local list = {}
			local isArray = true

			for key in pairs(value) do
				if type(key) ~= 'number' then
					isArray = false
					break
				end
			end

			if isArray then
				for index, item in ipairs(value) do
					list[index] = DropdownCanonical(reverse, labels, item)
				end
			else
				-- Obsidian 的多选下拉回调给的是 { [显示文本] = true } 映射。
				for key, active in pairs(value) do
					if active then
						list[#list + 1] = DropdownCanonical(reverse, labels, key)
					end
				end
			end

			return list
		end

		local canonical = reverse[value]

		if canonical ~= nil then
			return canonical
		end
		if labels then
			for key, label in pairs(labels) do
				if label == value then
					return key
				end
			end
		end

		return value
	end

	local function LocalizeDropdown(values, title, labelsOverride)
		local labels = labelsOverride or DropdownText[title]
		local display, reverse = {}, {}

		for index, value in ipairs(values) do
			local label = labels and labels[value] or value

			display[index] = label

			if reverse[label] == nil then
				reverse[label] = value
			end
		end

		return display, reverse, labels
	end

	local function AddDropdown(box, info, tab)
		local callback = info.Callback
		local values = type(info.Values) == 'table' and info.Values or {}
		local multi = info.Multi == true
		local displayValues, reverse, labels = LocalizeDropdown(values, info.Title, info.Labels)
		local element = {
			__type = 'Dropdown',
			Title = info.Title,
			Flag = info.Flag,
			Value = info.Value,
		}

		local before = Snapshot(box.Container)
		local object
		local ok, err = pcall(function()
			object = box:AddDropdown(NextIndex(info.Flag or 'Drp'), {
				Text = tostring(info.Title or '下拉框'),
				Values = displayValues,
				Default = DropdownDisplay(labels, info.Value),
				Multi = multi,
				Tooltip = info.Desc,
				Callback = function(newValue)
					local canonical = DropdownCanonical(reverse, labels, newValue)

					element.Value = canonical

					if callback then
						callback(canonical)
					end
				end,
			})
		end)

		if not ok or not object then
			warn('[YZ] 下拉框创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = object
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, newValue)
				element.Value = newValue

				local display = DropdownDisplay(labels, newValue)

				if multi and type(display) ~= 'table' then
					display = (display ~= nil and display ~= false) and { display } or {}
				end

				pcall(function()
					object:SetValue(display)
				end)
			end
			element.Select = function(_, newValue)
				local display = DropdownDisplay(labels, newValue)

				if multi and type(display) ~= 'table' then
					display = (display ~= nil and display ~= false) and { display } or {}
				end

				pcall(function()
					object:SetValue(display)
				end)
			end
			element.Refresh = function(_, newValues)
				if type(newValues) ~= 'table' then
					return
				end

				local refreshed, refreshedReverse = LocalizeDropdown(newValues, info.Title, info.Labels)

				reverse = refreshedReverse

				pcall(function()
					object:SetValues(refreshed)
				end)
			end
			element.Get = function()
				return element.Value
			end
			element.Destroy = function()
				pcall(function()
					object:Destroy()
				end)
			end
		end

		return Finish(element, tab)
	end

	local function AddButton(box, info, tab)
		local callback = info.Callback
		local element = {
			__type = 'Button',
			Title = info.Title,
			Flag = info.Flag,
		}

		local before = Snapshot(box.Container)
		local object
		local ok, err = pcall(function()
			object = box:AddButton({
				Text = tostring(info.Title or '按钮'),
				Tooltip = info.Desc,
				Func = function()
					if callback then
						callback(element)
					end
				end,
			})
		end)

		if not ok or not object then
			warn('[YZ] 按钮创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = object
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function() end
			element.Destroy = function()
				pcall(function()
					object:Destroy()
				end)
			end
		end

		-- 次要操作：放在主按钮下方，沿用原按钮的回调。
		if type(info.Sub) == 'table' then
			local sub = info.Sub
			local subOk = pcall(function()
				box:AddButton({
					Text = tostring(sub.Title or sub.Name or '次要操作'),
					Tooltip = sub.Desc,
					Func = function()
						if type(sub.Callback) == 'function' then
							sub.Callback(element)
						end
					end,
				})
			end)

			if not subOk then
				warn('[YZ] 次要按钮创建失败：' .. tostring(sub.Title or sub.Name))
			end
		end

		return Finish(element, tab)
	end

	local function AddInput(box, info, tab)
		local callback = info.Callback
		local element = {
			__type = 'Input',
			Title = info.Title,
			Flag = info.Flag,
			Value = tostring(info.Value or ''),
		}

		local before = Snapshot(box.Container)
		local object
		local ok, err = pcall(function()
			object = box:AddInput(NextIndex(info.Flag or 'Inp'), {
				Text = tostring(info.Title or '输入框'),
				Default = element.Value,
				Placeholder = tostring(info.Placeholder or ''),
				Finished = info.Finished == true,
				Tooltip = info.Desc,
				Callback = function(text)
					element.Value = tostring(text or '')

					if callback then
						callback(element.Value)
					end
				end,
			})
		end)

		if not ok or not object then
			warn('[YZ] 输入框创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = object
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, text)
				element.Value = tostring(text or '')

				pcall(function()
					object:SetValue(element.Value)
				end)
			end
			element.Get = function()
				return element.Value
			end
			element.Destroy = function()
				pcall(function()
					object:Destroy()
				end)
			end
		end

		return Finish(element, tab)
	end

	local function AddColorpicker(box, info, tab)
		local callback = info.Callback
		local default = typeof(info.Default) == 'Color3' and info.Default or Color3.new(1, 1, 1)

		local element = {
			__type = 'Colorpicker',
			Title = info.Title,
			Flag = info.Flag,
			Default = default,
			Transparency = tonumber(info.Transparency) or 0,
		}

		local before = Snapshot(box.Container)
		local label, picker
		local ok, err = pcall(function()
			label = box:AddLabel({Text = tostring(info.Title or '颜色')})

			if label then
				picker = label:AddColorPicker(NextIndex(info.Flag or 'Clr'), {
					Default = default,
					Title = tostring(info.Title or '颜色'),
					Callback = function(color)
						element.Default = color
						element.Transparency = picker and tonumber(picker.Transparency) or 0

						if callback then
							callback(color)
						end
					end,
				})
			end
		end)

		if not ok or not picker then
			warn('[YZ] 颜色选择器创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = picker
			element.Label = label
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, color, transparency)
				if type(color) == 'string' then
					color = ToColor(color, element.Default)
				end

				if typeof(color) ~= 'Color3' then
					return
				end

				element.Default = color
				element.Transparency = tonumber(transparency) or element.Transparency

				pcall(function()
					picker:SetValueRGB(color, element.Transparency)
				end)
			end
			element.Get = function()
				return element.Default
			end
			element.Destroy = function()
				pcall(function()
					if picker then
						picker:Destroy()
					end
					if label then
						label:Destroy()
					end
				end)
			end
		end

		return Finish(element, tab)
	end

	local function AddKeybind(box, info, tab)
		local callback = info.Callback
		local element = {
			__type = 'Keybind',
			Title = info.Title,
			Flag = info.Flag,
			Value = tostring(info.Value or 'None'),
		}

		local before = Snapshot(box.Container)
		local label, picker
		local ok, err = pcall(function()
			label = box:AddLabel({Text = tostring(info.Title or '按键')})

			if label then
				picker = label:AddKeyPicker(NextIndex(info.Flag or 'Key'), {
					Text = tostring(info.Title or '按键'),
					Default = element.Value,
					Mode = 'Press',
					Callback = function() end,
					ChangedCallback = function(keycode)
						local name = typeof(keycode) == 'EnumItem' and keycode.Name or tostring(keycode)

						element.Value = name

						if callback then
							callback(name)
						end
					end,
				})
			end
		end)

		if not ok or not picker then
			warn('[wx] 按键绑定创建失败：' .. tostring(info.Title) .. ' ' .. tostring(err))
		else
			element.Object = picker
			element.Label = label
			element.ElementFrame = FindNewFrame(box.Container, before)
			element.Set = function(_, key)
				element.Value = tostring(key or 'None')

				pcall(function()
					picker:SetValue({element.Value, 'Press', {}})
				end)
			end
			element.Get = function()
				return element.Value
			end
			element.Destroy = function()
				pcall(function()
					if picker then
						picker:Destroy()
					end
					if label then
						label:Destroy()
					end
				end)
			end
		end

		return Finish(element, tab)
	end

	------------------------------------------------------------------
	-- 分组图标（找不到图标名时 Obsidian 会自动忽略，不会报错）
	------------------------------------------------------------------
	local SectionIcons = {
		['官方社区'] = 'users',
		['静默自瞄'] = 'crosshair',
		['枪械修改'] = 'wrench',
		['Rage'] = 'flame',
		['反自瞄'] = 'shield',
		['武器'] = 'gun',
		['透视（ESP）'] = 'eye',
		['透视 - 材质'] = 'layers',
		['透视 - 方框'] = 'square',
		['透视 - 信息'] = 'info',
		['透视 - 线条'] = 'spline',
		['透视 - 声音'] = 'volume-2',
		['第三人称'] = 'camera',
		['相机'] = 'focus',
		['视图模型透视'] = 'scan-eye',
		['角色替换'] = 'user-round',
		['命中效果'] = 'crosshair',
		['子弹轨迹'] = 'route',
		['命中音效'] = 'volume-1',
		['击杀音效'] = 'volume-2',
		['连跳'] = 'move-vertical',
		['自动侧移'] = 'move-horizontal',
		['光照'] = 'sun',
		['效果'] = 'sparkles',
		['天空盒'] = 'cloud',
		['皮肤更换器'] = 'palette',
		['手套'] = 'hand',
		['名称伪造'] = 'signature',
		['外观'] = 'brush',
		['配置'] = 'save',
		['窗口'] = 'app-window',
		['界面显示'] = 'layout-dashboard',
	}

	local TabDescriptions = {
		['战斗'] = '静默自瞄 / 武器修改',
		['rage'] = 'Ragebot / 反自瞄 / 换弹',
		['视觉'] = '透视 / 命中标记 / 轨迹',
		['移动'] = '连跳 / 自动侧移',
		['世界'] = '光照 / 天空盒 / 天气',
		['杂项'] = '名称伪造 / 配置 / 界面',
		['功能列表'] = '全部功能 / 按键绑定',
		['皮肤'] = '皮肤 / 手套 / 武器',
	}

	------------------------------------------------------------------
	-- 标签页 / 分组
	------------------------------------------------------------------
	local TabMeta = {}
	TabMeta.__index = TabMeta

	function TabMeta:Weigh(weight)
		self._weight[self._side] = (self._weight[self._side] or 0) + (tonumber(weight) or 1)
	end

	function TabMeta:Section(info)
		self._section = info or {}
		self._box = nil

		return self
	end

	-- 给需要自绘网格的页面（皮肤页）用：返回一个铺满标签页、可滚动的容器。
	-- Obsidian 的标签页没有 WindUI 的 UIElements，所以这里单独创建。
	function TabMeta:GetGridPage()
		local raw = self.Raw

		if not raw then
			return nil
		end
		if self._gridPage and self._gridPage.Parent then
			return self._gridPage
		end
		local parent = raw.Container

		if not parent and raw.Sides then
			local side = raw.Sides[1]

			parent = side and side.Parent
		end
		if not parent then
			return nil
		end

		local page = Instance.new'ScrollingFrame'

		page.Name = 'WXGridPage'
		page.BackgroundTransparency = 1
		page.BorderSizePixel = 0
		page.Size = UDim2.fromScale(1, 1)
		page.AutomaticCanvasSize = Enum.AutomaticSize.Y
		page.CanvasSize = UDim2.fromScale(0, 0)
		page.ScrollBarThickness = 0
		page.ScrollBarImageTransparency = 1
		page.ZIndex = 5
		page.Parent = parent

		local padding = Instance.new'UIPadding'

		padding.PaddingTop = UDim.new(0, 7)
		padding.PaddingBottom = UDim.new(0, 7)
		padding.PaddingLeft = UDim.new(0, 7)
		padding.PaddingRight = UDim.new(0, 7)
		padding.Parent = page

		self._gridPage = page

		return page
	end

	function TabMeta:Box()
		if self._box and not self._box.Destroyed then
			return self._box
		end

		local section = self._section or {}
		local side = (self._weight[1] <= self._weight[2]) and 1 or 2
		local box = self.Raw:AddGroupbox({
			Name = tostring(section.Title or self.Title),
			IconName = section.Icon or SectionIcons[section.Title],
			Side = side,
		})

		self._side = side
		self._weight[side] = self._weight[side] + 2
		self._box = box

		return box
	end

	function TabMeta:Toggle(info)
		return AddToggle(self:Box(), info or {}, self)
	end

	function TabMeta:Checkbox(info)
		return AddToggle(self:Box(), info or {}, self)
	end

	function TabMeta:Slider(info)
		return AddSlider(self:Box(), info or {}, self)
	end

	function TabMeta:Dropdown(info)
		return AddDropdown(self:Box(), info or {}, self)
	end

	function TabMeta:Button(info)
		return AddButton(self:Box(), info or {}, self)
	end

	function TabMeta:Input(info)
		return AddInput(self:Box(), info or {}, self)
	end

	function TabMeta:Colorpicker(info)
		return AddColorpicker(self:Box(), info or {}, self)
	end

	function TabMeta:Keybind(info)
		return AddKeybind(self:Box(), info or {}, self)
	end

	function TabMeta:Paragraph(info)
		info = info or {}
		info.Title = info.Title or info.Content or ''

		return AddButton(self:Box(), info, self)
	end

	------------------------------------------------------------------
	-- 浮动面板（按键提示用）
	------------------------------------------------------------------
	local PanelMeta = {}
	PanelMeta.__index = PanelMeta

	function PanelMeta:SetVisible(visible)
		self.Frame.Visible = visible == true
	end

	function PanelMeta:Destroy()
		pcall(function()
			self.Frame:Destroy()
		end)
	end

	local function CreatePanel(info)
		info = info or {}

		local parent = Lib.ScreenGui

		if not parent then
			local ok, gui = pcall(function()
				return (gethui or function()
					return game:GetService'CoreGui'
				end)()
			end)

			parent = (ok and gui) or game:GetService'CoreGui'
		end

		local frame = Instance.new'Frame'

		frame.Name = info.Name or 'YZPanel'
		frame.AnchorPoint = info.AnchorPoint or Vector2.new(0, 0)
		frame.Position = info.Position or UDim2.new(0, 16, 0.5, -80)
		frame.Size = info.Size or UDim2.fromOffset(160, 80)
		frame.BackgroundColor3 = Lib.Scheme.MainColor
		frame.BackgroundTransparency = 0.1
		frame.BorderSizePixel = 0
		frame.Visible = info.Visible == true
		frame.ZIndex = 60
		frame.Parent = parent

		local corner = Instance.new'UICorner'

		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = frame

		local stroke = Instance.new'UIStroke'

		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Lib.Scheme.OutlineColor
		stroke.Thickness = 1
		stroke.Transparency = 1
		stroke.Parent = frame

		local title = Instance.new'TextLabel'

		title.Name = 'Title'
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromOffset(10, 6)
		title.Size = UDim2.new(1, -20, 0, 18)
		title.Font = Enum.Font.GothamBold
		title.Text = tostring(info.Title or '')
		title.TextColor3 = ToColor(info.TitleColor and info.TitleColor:ToHex(), Lib.Scheme.FontColor)
		title.TextSize = 13
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.ZIndex = 61
		title.Parent = frame

		local content = Instance.new'Frame'

		content.Name = 'Content'
		content.BackgroundTransparency = 1
		content.Position = UDim2.fromOffset(6, 27)
		content.Size = UDim2.new(1, -12, 1, -33)
		content.ZIndex = 61
		content.Parent = frame

		local dragStart, startPosition, dragConnection

		title.Active = true

		title.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end

			dragStart = input.Position
			startPosition = frame.Position

			if dragConnection then
				dragConnection:Disconnect()
			end

			dragConnection = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragStart = nil

					if dragConnection then
						dragConnection:Disconnect()
						dragConnection = nil
					end
				elseif dragStart then
					local delta = input.Position - dragStart

					frame.Position = UDim2.new(
						startPosition.X.Scale,
						startPosition.X.Offset + delta.X,
						startPosition.Y.Scale,
						startPosition.Y.Offset + delta.Y
					)
				end
			end)
		end)

		return setmetatable({
			Frame = frame,
			Content = content,
			Title = title,
			Stroke = stroke,
		}, PanelMeta)
	end

	------------------------------------------------------------------
	-- 窗口
	------------------------------------------------------------------
	local WindowMeta = {}
	WindowMeta.__index = WindowMeta

	function WindowMeta:Tab(info)
		info = info or {}

		local title = tostring(info.Title or '标签页')
		local raw = self.Raw:AddTab(title, info.Icon, info.Description or TabDescriptions[title])

		local tab = setmetatable({
			Raw = raw,
			Title = title,
			Icon = info.Icon,
			SectionTitle = nil,
			_weight = {0, 0},
			_side = 1,
			_box = nil,
			_section = nil,
		}, TabMeta)

		self.Tabs[#self.Tabs + 1] = tab

		return tab
	end

	function WindowMeta:Section(info)
		info = info or {}

		-- 原版 WindUI 里这是「侧栏分组」，一个分组下面挂多个标签页；
		-- Obsidian 没有分组，这里压平成独立标签页：第一页用分组名，
		-- 其余用「分组前两字·页面名」，既保留归属感也不会重名。
		local title = tostring(info.Title or '分组')
		local created = 0

		return {
			Title = title,
			Icon = info.Icon,
			Tab = function(_, tabInfo)
				created = created + 1

				local name = title
				local inner = tabInfo and tabInfo.Title

				if created > 1 and type(inner) == 'string' and inner ~= '' then
					local prefix = title

					if utf8 and utf8.offset then
						local stop = (utf8.offset(title, 3) or (#title + 1)) - 1

						prefix = title:sub(1, stop)
					end

					name = prefix .. '·' .. inner
				end

				return WindowMeta.Tab(self, {
					Title = name,
					Icon = info.Icon,
					Description = tabInfo and tabInfo.Description,
				})
			end,
		}
	end

	function WindowMeta:Dialog(info)
		info = info or {}

		local buttons = {}
		local list = info.Buttons or {}

		for index, button in ipairs(list) do
			local variant = button.Variant

			if variant == 'Secondary' then
				variant = 'Ghost'
			end

			buttons['WXButton' .. index] = {
				Title = tostring(button.Title or '确定'),
				Variant = variant or 'Primary',
				Order = index,
				Callback = button.Callback,
			}
		end

		local ok, dialog = pcall(function()
			return self.Raw:AddDialog(NextIndex('WXDialog'), {
				Title = tostring(info.Title or 'WX HUB'),
				Description = tostring(info.Content or ''),
				AutoDismiss = true,
				OutsideClickDismiss = true,
				FooterButtons = buttons,
			})
		end)

		if not ok then
			warn('[YZ] 弹窗创建失败：' .. tostring(dialog))
		end

		return dialog
	end

	function WindowMeta:SetToggleKey(key)
		if typeof(key) == 'EnumItem' then
			Lib.ToggleKeybind = key
		end
	end

	function WindowMeta:SetBackgroundImage(image)
		pcall(function()
			self.Raw:SetBackgroundImage(image)
		end)
	end

	function WindowMeta:SetBackgroundImageTransparency(transparency)
		pcall(function()
			self.Raw:SetBackgroundImageTransparency(transparency)
		end)
	end

	function WindowMeta:IsResizable() end

	function WindowMeta:SetPanelBackground() end

	function WindowMeta:OnDestroy(callback)
		if type(callback) == 'function' then
			Lib:OnUnload(callback)
		end
	end

	--------------------------------------------------------------
	-- 对外兼容层（原来脚本里的 ac）
	--------------------------------------------------------------
	local Facade = setmetatable({}, {
		__index = Lib,
	})

	Facade.Creator = {
		Font = 'rbxasset://fonts/families/GothamSSm.json',
		GetThemeProperty = function(_, key)
			if key == 'Text' then
				return Lib.Scheme.FontColor
			elseif key == 'Placeholder' then
				return Lib.Scheme.FontColor:Lerp(Lib.Scheme.MainColor, 0.45)
			elseif key == 'Primary' or key == 'Accent' then
				return Lib.Scheme.AccentColor
			elseif key == 'ElementBackground' then
				return Lib.Scheme.MainColor
			elseif key == 'ElementBackgroundHover' then
				return Lib.Scheme.MainColor:Lerp(Lib.Scheme.AccentColor, 0.08)
			elseif key == 'Background' or key == 'Dialog' then
				return Lib.Scheme.BackgroundColor
			end

			return nil
		end,
	}

	function Facade:CreateWindow(info)
		info = info or {}

		local size = info.Size

		if typeof(size) ~= 'UDim2' then
			size = UDim2.fromOffset(900, 560)
		end

		local ok, raw = pcall(function()
			return Lib:CreateWindow({
				Title = tostring(info.Title or 'WX HUB'),
				Footer = tostring(info.Author or ''),
				Icon = info.Icon,
				IconSize = UDim2.fromOffset(30, 30),
				Size = size,
				CornerRadius = 10,
				AutoShow = true,
				Center = true,
				Resizable = true,
				ShowCustomCursor = false,
				NotifySide = 'Right',
				ToggleKeybind = info.ToggleKey or Enum.KeyCode.K,
				MinContainerWidth = 240,
				SidebarCompacted = false,
				EnableCompacting = true,
				EnableSidebarResize = false,
				Animations = {
					ToggleWindow = true,
					TabSwitch = true,
					Groupbox = true,
					Dropdown = true,
					KeyPicker = true,
				},
			})
		end)

		if not ok or not raw then
			error('[YZ] Obsidian 窗口创建失败：' .. tostring(raw))
		end

		Lib.ForceCheckbox = true
		Lib:SetNotifySide('Right')

		local window = setmetatable({
			Raw = raw,
			Tabs = {},
			ConfigManager = ConfigManager,
			PendingFlags = nil,
			UIElements = nil,
			Closed = false,
			Destroyed = false,
			Size = size,
		}, WindowMeta)

		window.ConfigManager:CreateConfig('WX HUB'):SetAsCurrent()

		Lib:OnUnload(function()
			window.Destroyed = true
		end)

		-- 同步「窗口是否关闭」，原来的按键弹窗/提示逻辑靠这个字段判断
		local runService = game:GetService'RunService'
		local syncConnection = runService.RenderStepped:Connect(function()
			window.Closed = not Lib.Toggled
		end)

		Lib:OnUnload(function()
			pcall(function()
				syncConnection:Disconnect()
			end)
		end)

		return window
	end

	function Facade:Unload()
		if Lib.Unloaded then
			return
		end

		Lib:Unload()
	end

	function Facade:Panel(info)
		return CreatePanel(info)
	end

	function Facade:GetThemes()
		local list = {}

		for _, name in ipairs(ThemeOrder) do
			list[name] = true
		end

		return list
	end

	function Facade:GetCurrentTheme()
		return CurrentTheme
	end

	function Facade:SetTheme(name)
		return ApplyTheme(name)
	end

	function Facade:AddTheme(info)
		if type(info) == 'table' and type(info.Name) == 'string' then
			if not ThemeData[info.Name] then
				ThemeOrder[#ThemeOrder + 1] = info.Name
			end

			ThemeData[info.Name] = ThemeData[info.Name] or {
				name = info.Name,
				bg = {'#0F0F0F', '#0F0F0F'},
				panel = {'#191919', '#191919'},
				accent = {'#7D55FF', '#7D55FF'},
				text = '#FFFFFF',
				muted = '#A3A3A3',
				icon = '#FFFFFF',
				element = '#282828',
				hover = '#1F1F1F',
			}
		end
	end

	function Facade:Notify(info, extra)
		if type(info) == 'table' then
			local ok, result = pcall(function()
				return Lib:Notify({
					Title = tostring(info.Title or info.title or 'YZ HUB'),
					Description = tostring(info.Content or info.Description or info.description or ''),
					Time = tonumber(info.Duration or info.Time) or 4,
					Icon = info.Icon,
				})
			end)

			return ok and result or nil
		end

		local ok, result = pcall(function()
			return Lib:Notify(info, extra)
		end)

		return ok and result or nil
	end

	ObsidianUI.Library = Lib
	ObsidianUI.Window = Facade
	ObsidianUI.ConfigManager = ConfigManager
	ObsidianUI.Themes = ThemeData
	ObsidianUI.CreatePanel = CreatePanel
	ObsidianUI.Add = {
		Toggle = AddToggle,
		Slider = AddSlider,
		Dropdown = AddDropdown,
		Button = AddButton,
		Input = AddInput,
		Colorpicker = AddColorpicker,
		Keybind = AddKeybind,
	}
	ObsidianUI.RegisterFlag = RegisterFlag
	ObsidianUI.AddThemeHook = function(fn)
		if type(fn) == 'function' then
			ThemeHooks[#ThemeHooks + 1] = fn
		end
	end
	ObsidianUI.Folder = Folder
	ObsidianUI.SectionIcons = SectionIcons

	ac = Facade
end

local WXHUB_Labels = {
	['Action Target Part'] = '动作目标部位',
	['Aim Modifier'] = '瞄准倍率',
	['Aim Multipler'] = '瞄准倍率',
	['Aim Type'] = '瞄准类型',
	['Aimbot'] = '自瞄',
	['Always Backstab'] = '总是背刺',
	['Ambient'] = '环境光',
	['ammo'] = '弹药',
	['Ammo'] = '弹药',
	['Amount'] = '数量',
	['Anchor'] = '位置',
	['Animate'] = '动画',
	['Animate Speed'] = '动画速度',
	['Animation'] = '动画',
	['Animation Player'] = '动画播放器',
	['Anti Aim'] = '反自瞄',
	['anti knife'] = '防刀',
	['Aspect Ratio'] = '画面比例',
	['Atmosphere'] = '大气',
	['Atmosphere Density'] = '大气密度',
	['Atmosphere Glare'] = '大气眩光',
	['Atmosphere Haze'] = '大气雾霾',
	['Atmosphere Offset'] = '大气偏移',
	['attack mode'] = '攻击模式',
	['Aura'] = '光环',
	['Aura Type'] = '光环类型',
	['Auto Ban Map'] = '自动禁用地图',
	['Auto Ban Weapons'] = '自动禁用武器',
	['auto crouch'] = '自动蹲下',
	['Auto Loadout'] = '自动配装',
	['Auto Respawn'] = '自动重生',
	['Auto Slide'] = '自动滑铲',
	['autoload: none'] = '自动加载：无',
	['AutoShoot'] = '自动开火',
	['Avatar'] = '头像',
	['Backpack Spoofing'] = '背包伪装',
	['Ban Map'] = '禁用地图',
	['Bloom'] = '泛光',
	['BloomEffect'] = '泛光效果',
	['Blur'] = '模糊',
	['BlurEffect'] = '模糊效果',
	['Body'] = '身体',
	['Box'] = '方框',
	['Box Fill'] = '方框填充',
	['Box Outline'] = '方框轮廓',
	['Brightness'] = '亮度',
	['Bullet Tracers'] = '子弹轨迹',
	['Chams'] = '材质透视',
	['Character'] = '角色',
	['Checks'] = '检查项',
	['Class'] = '类别',
	['Clear'] = '清除',
	['Clear Spawned'] = '清除已生成',
	['ClockTime'] = '时间',
	['Clone Lifetime'] = '残影持续时间',
	['Clone Transparency'] = '残影透明度',
	['Closest Part'] = '最近部位',
	['Color'] = '颜色',
	['Color Correction'] = '色彩校正',
	['ColorCorrectionEffect'] = '色彩校正效果',
	['Colors'] = '配色',
	['ColorShift_Bottom'] = '底部色偏',
	['ColorShift_Top'] = '顶部色偏',
	['config name'] = '配置名称',
	['Configs'] = '配置',
	['console'] = '主机',
	['Contrast'] = '对比度',
	['Cooldowns'] = '冷却',
	['Cosmetic'] = '皮肤',
	['Create'] = '创建',
	['Custom Animation'] = '自定义动画',
	['Custom Color'] = '自定义颜色',
	['Custom Tracers'] = '自定义曳光弹',
	['Dash Cooldown'] = '冲刺冷却',
	['Delete'] = '删除',
	['Depth Of Field'] = '景深',
	['DepthOfFieldEffect'] = '景深效果',
	['Device'] = '设备',
	['device'] = '设备',
	['Disable Animations'] = '禁用动画',
	['Disable Hurt Effect'] = '禁用受伤效果',
	['Disable ingame Damage Numbers'] = '禁用游戏内伤害数字',
	['Disable On Reload'] = '换弹时禁用',
	['Disable On Scope'] = '开镜时禁用',
	['Disabled Animations'] = '禁用动画项',
	['Display Name'] = '显示名称',
	['Distance'] = '距离',
	['Distance Color'] = '距离颜色',
	['Distance Size'] = '距离大小',
	['Duration'] = '持续时间',
	['Effects'] = '视觉效果',
	['Eliminated {target}'] = '淘汰 {target}',
	['Enable'] = '启用',
	['enable'] = '启用',
	['Enabled'] = '启用',
	['End'] = '结束',
	['EnvironmentDiffuseScale'] = '环境漫反射',
	['EnvironmentSpecularScale'] = '环境镜面反射',
	['ESP'] = '透视',
	['esp engine not loaded'] = 'ESP 引擎未加载',
	['Exploits'] = '漏洞利用',
	['Export Theme'] = '导出主题',
	['ExposureCompensation'] = '曝光补偿',
	['FarIntensity'] = '远距强度',
	['Faster Reload'] = '快速换弹',
	['Fill Color'] = '填充颜色',
	['Fill Transparency'] = '填充透明度',
	['Fire Cooldown'] = '开火冷却',
	['Fire Cooldown Delay'] = '开火冷却延迟',
	['Firing'] = '射击',
	['First Ban'] = '首个禁用',
	['flick'] = '甩枪',
	['Flick Radius'] = '甩枪半径',
	['Flick Speed'] = '甩枪速度',
	['Flickbot'] = '甩枪',
	['Fly'] = '飞行',
	['Fly Speed'] = '飞行速度',
	['FocusDistance'] = '对焦距离',
	['FogColor'] = '雾颜色',
	['FogEnd'] = '雾结束',
	['FogStart'] = '雾开始',
	['Font'] = '字体',
	['FOV Follow'] = '视野跟随',
	['FOV Transparency'] = '视野圈透明度',
	['fps'] = 'FPS',
	['Full Auto'] = '全自动',
	['General'] = '透视ESP',
	['GlobalShadows'] = '全局阴影',
	['Glow'] = '泛光',
	['Glow Intensity'] = '泛光强度',
	['Grab Drops'] = '自动拾取',
	['Gun Mods'] = '枪械修改',
	['Head'] = '头部',
	['health'] = '生命',
	['Health Bar'] = '血条',
	['Hit Chance'] = '命中率',
	['Hit Effects'] = '命中效果',
	['Hit Notify'] = '命中提示',
	['Hit Part'] = '命中部位',
	['Hit Sounds'] = '命中音效',
	['Humanize'] = '拟人化',
	['Humanoid'] = '人形',
	['id (ex: 1234567891)'] = '动画 ID（例如 1234567891）',
	['Image'] = '图片',
	['Import Theme'] = '导入主题',
	['Individual Mode'] = '独立模式',
	['Infinite Jump'] = '无限跳跃',
	['Influencer'] = '影响者',
	['InFocusRadius'] = '对焦半径',
	['Intensity'] = '强度',
	['Interface'] = '界面',
	['Keybind List'] = '按键列表',
	['Kill Notify'] = '击杀提示',
	['Kill Sound'] = '击杀音效',
	['Kills'] = '击杀',
	['Knife'] = '刀具',
	['Legitbot'] = '战斗',
	['Lerp'] = '平滑',
	['Level'] = '等级',
	['level'] = '等级',
	['Load'] = '加载',
	['Loadout'] = '配装',
	['Local'] = '本地',
	['Lootbox'] = '战利品箱',
	['manipulated'] = '可操控',
	['Manipulation'] = '弹道操控',
	['Material'] = '材质',
	['Material Override'] = '材质覆盖',
	['Melee'] = '近战',
	['Melee Cooldown'] = '近战冷却',
	['Melee Modifier'] = '近战倍率',
	['Menu'] = '菜单',
	['Menu Key'] = '菜单按键',
	['Misc'] = '杂项',
	['Miscellaneous'] = '杂项功能',
	['mobile'] = '移动端',
	['Modifiers'] = '数值修改',
	['Movement'] = '移动',
	['Name'] = '名称',
	['Name Color'] = '名称颜色',
	['Name Size'] = '名称大小',
	['Nametag Spoof'] = '名称标签伪装',
	['Nametag Status'] = '名称标签状态',
	['NearIntensity'] = '近距强度',
	['No Burn Effect'] = '无灼烧效果',
	['No Flash'] = '无闪光',
	['No Freeze'] = '无冰冻',
	['No Impact Markers'] = '无弹着点标记',
	['No Molotov'] = '无燃烧弹',
	['No Muzzle Flash'] = '无枪口火焰',
	['No Smoke'] = '无烟雾',
	['No Spread'] = '无散布',
	['NO TARGET'] = '无目标',
	['Noclip'] = '穿墙',
	['Notify Duration'] = '提示时长',
	['Offset'] = '偏移',
	['On Scope'] = '开镜时',
	['OutdoorAmbient'] = '室外环境光',
	['Outline'] = '轮廓',
	['Outline Color'] = '轮廓颜色',
	['Outline Transparency'] = '轮廓透明度',
	['Override Global Configuration'] = '覆盖全局配置',
	['Override Weapon Status'] = '覆盖武器状态',
	['pc'] = 'PC',
	['ping'] = '延迟',
	['Pitch'] = '俯仰',
	['Pitch Angle'] = '俯仰角度',
	['Pitch Offset'] = '俯仰偏移',
	['Preview Sound'] = '试听音效',
	['Primary'] = '主武器',
	['priority weapon'] = '优先武器',
	['Profile'] = '资料',
	['Properties'] = '环境属性',
	['Property'] = '属性',
	['Radius'] = '半径',
	['Ragebot'] = 'Ragebot',
	['ragebot'] = 'ragebot',
	['ragebot method'] = '暴力模式',
	['Rank'] = '段位',
	['Rank Spoof'] = '段位伪装',
	['Rate'] = '速率',
	['Reaction Time'] = '反应时间',
	['Recoil'] = '后坐力',
	['Recoil Modifier'] = '后坐力倍率',
	['Refresh'] = '刷新',
	['region'] = '地区',
	['Rejoin'] = '重新加入',
	['Reload'] = '换弹',
	['Reloading'] = '换弹中',
	['Remove Default Hitsound'] = '移除默认命中音效',
	['Remove Gun Tracers'] = '移除枪械曳光弹',
	['Roblox Employee'] = 'Roblox 员工',
	['Rotation Speed'] = '旋转速度',
	['Saturation'] = '饱和度',
	['Save'] = '保存',
	['Second Ban'] = '第二个禁用',
	['Secondary'] = '副武器',
	['Select'] = '选择',
	['Selected'] = '已选',
	['Selected Item'] = '选择武器',
	['Set Autoload'] = '设为自动加载',
	['Settings'] = '设置',
	['ShadowSoftness'] = '阴影柔和度',
	['Shimmer'] = '闪烁',
	['Shoot Delay'] = '开火延迟',
	['Shoot Sounds'] = '射击音效',
	['Shoot Volume'] = '射击音量',
	['Short'] = '简称',
	['Show Fill'] = '显示填充',
	['Show FOV'] = '显示视野圈',
	['Silent Aim'] = '静默自瞄',
	['Silent Aim: Customization'] = '静默自瞄 · 自定义',
	['Size'] = '大小',
	['Skybox'] = '天空盒',
	['Skybox Selected'] = '天空盒选择',
	['Slide Boost'] = '滑铲加速',
	['Slide Boost Speed'] = '滑铲加速速度',
	['Smoothing'] = '平滑度',
	['Sounds'] = '音效',
	['Spawn Loot'] = '生成战利品',
	['Speed'] = '速度',
	['Spinbot'] = '旋转',
	['Spinbot Speed'] = '旋转自瞄速度',
	['Spoof FPS'] = '伪装 FPS',
	['Spoof Ping'] = '伪装延迟',
	['Spoof Server Region'] = '伪装服务器地区',
	['Spoofing'] = '伪装',
	['Start'] = '起始',
	['Status'] = '状态',
	['streak'] = '连胜',
	['Sun Rays'] = '阳光射线',
	['SunRaysEffect'] = '阳光射线效果',
	['Swap Melee When No Ammo'] = '无弹药时切换近战',
	['Swap Weapon'] = '切换武器',
	['swap weapon on empty'] = '弹药耗尽时切换武器',
	['swap when'] = '切换时机',
	['Target Distance'] = '目标距离',
	['Target HUD'] = '目标 HUD',
	['Target Method'] = '目标来源',
	['Target Part Air'] = '空中目标部位',
	['Target Part Ground'] = '地面目标部位',
	['Team Check'] = '队伍检查',
	['Technology'] = '渲染技术',
	['Texture'] = '纹理',
	['Thickness'] = '粗细',
	['Third Person'] = '第三人称',
	['Threshold'] = '阈值',
	['Through Walls'] = '穿墙显示',
	['TintColor'] = '色调颜色',
	['Title'] = '标题',
	['Transparency'] = '透明度',
	['Trigger'] = '触发',
	['Triggerbot'] = '自动扳机',
	['Tripmines Trigger'] = '地雷触发',
	['Unarmed'] = '徒手',
	['unknown'] = '未知',
	['Unload'] = '卸载',
	['Unlock Mouse'] = '解锁鼠标',
	['user id'] = '用户 ID',
	['Username'] = '用户名',
	['Utility'] = '道具',
	['Utility ESP'] = '辅助透视',
	['Utility Whitelist'] = '道具白名单',
	['Verified Badge'] = '认证徽章',
	['Viewmodel'] = '第一人称',
	['Visuals'] = '视觉',
	['void attack time'] = '攻击时间',
	['void hide time'] = '隐藏时间',
	['void settle time'] = '稳定时间',
	['void spam'] = '虚空连发',
	['Volume'] = '音量',
	['waiting for target'] = '等待目标',
	['Watermark'] = '水印',
	['Watermark Fields'] = '水印字段',
	['weapon'] = '武器',
	['Weapon Name'] = '武器名称',
	['Weapons'] = '武器',
	['Weather'] = '天气',
	['Whitelist Part'] = '白名单部位',
	['Wins'] = '胜利次数',
	['Winstreak'] = '连胜次数',
	['Wireframe'] = '线框',
	['World'] = '世界',
	['X'] = 'X',
	['Y'] = 'Y',
	['Yaw'] = '偏航',
	['Yaw Angle'] = '偏航角度',
	['Z'] = 'Z',
}
local WXHUB_OptionLabels = {
	['Aesthetic'] = '唯美',
	['Aesthetic Night'] = '唯美夜景',
	['Aim'] = '瞄准',
	['Aimbot'] = '自瞄',
	['AK47'] = 'AK47',
	['ammo'] = '弹药',
	['ammo reserve'] = '备用弹药',
	['Among Us'] = 'Among Us',
	['among us'] = 'Among Us',
	['angel'] = '天使',
	['Arena'] = '竞技场',
	['Attack'] = '攻击',
	['aurora'] = '极光',
	['Backrooms'] = '后室',
	['barrel'] = '枪管',
	['Battleground'] = '战场',
	['beam'] = '光束',
	['Big Arena'] = '大竞技场',
	['Big Backrooms'] = '大后室',
	['Big Crossroads'] = '大十字路口',
	['Big Graveyard'] = '大墓地',
	['Big Onyx'] = '大玛瑙',
	['Big Splash'] = '大水花',
	['Big Station'] = '大车站',
	['blackhole'] = '黑洞',
	['Bobbing'] = '晃动',
	['bonk'] = 'Bonk',
	['Bonk'] = 'Bonk',
	['Bottom'] = '底部',
	['Brick'] = '砖块',
	['Bridge'] = '桥梁',
	['bubble'] = '气泡',
	['celestial'] = '星界',
	['Center'] = '居中',
	['chain'] = '锁链',
	['Charge'] = '蓄力',
	['Charm'] = '挂饰',
	['Chess'] = '棋盘',
	['Clouds'] = '云层',
	['Compatibility'] = '兼容',
	['Construction'] = '工地',
	['Contraband'] = 'Contraband',
	['creamy'] = 'Creamy',
	['Crossbow'] = '弩',
	['Crossroads'] = '十字路口',
	['csgo'] = 'CS:GO',
	['custom'] = '自定义',
	['Custom'] = '自定义',
	['Deep Space'] = '深空',
	['Dimension'] = '维度',
	['disable'] = '关闭',
	['Docks'] = '码头',
	['down'] = '向下',
	['enable'] = '启用',
	['enemy'] = '敌方',
	['Equip'] = '装备',
	['Executor'] = '执行器',
	['fatality'] = 'Fatality',
	['Finisher'] = '击杀特效',
	['flame'] = '火焰',
	['Flashbang'] = '闪光弹',
	['flashed'] = '闪光',
	['ForceField'] = '力场',
	['Fps'] = '帧率',
	['Future'] = '未来',
	['Game'] = '游戏',
	['Gamepad'] = '手柄',
	['genesis'] = '创世',
	['Glass'] = '玻璃',
	['glitch'] = '故障',
	['glowing'] = '光辉',
	['Granite'] = '花岗岩',
	['Graveyard'] = '墓地',
	['Green Sky'] = '绿色天空',
	['Grenade'] = '手雷',
	['gun'] = '枪械',
	['heartrate'] = '心跳',
	['hearts'] = '爱心',
	['heavenly'] = '天界',
	['HitboxBody'] = '身体命中框',
	['HitboxHead'] = '头部命中框',
	['hitmarker'] = '命中标记',
	['Hitmarker'] = '命中标记',
	['HumanoidRootPart'] = '躯干',
	['Ice'] = '冰冷',
	['Iceberg'] = '冰山',
	['Idle'] = '待机',
	['Impulse'] = '冲刺',
	['in'] = '内部',
	['Inspect'] = '检视',
	['jitter'] = '抖动',
	['katana'] = '武士刀',
	['Landing'] = '落地',
	['LeftFoot'] = '左脚',
	['LeftHand'] = '左手',
	['LeftLowerArm'] = '左前臂',
	['LeftLowerLeg'] = '左小腿',
	['LeftUpperArm'] = '左上臂',
	['LeftUpperLeg'] = '左大腿',
	['lightning'] = '闪电',
	['LowerTorso'] = '下躯干',
	['M249'] = 'M249',
	['Marble'] = '大理石',
	['melee'] = '近战',
	['minecraft bow'] = '我的世界弓',
	['Minecraft Bow'] = '我的世界弓',
	['minecraft success bow hit'] = '我的世界弓命中',
	['Minecraft Success Bow Hit'] = '我的世界弓命中',
	['mist'] = '薄雾',
	['Molotov'] = '燃烧瓶',
	['moon'] = '月亮',
	['MouseKeyboard'] = '键鼠',
	['Museum'] = '博物馆',
	['Neon'] = '霓虹',
	['neon'] = '霓虹',
	['neverlose'] = 'Neverlose',
	['Onyx'] = '玛瑙',
	['orbs'] = '光球',
	['our'] = '我方',
	['out'] = '外部',
	['Ping'] = '延迟',
	['Pink Sky'] = '粉色天空',
	['Playground'] = '游乐场',
	['primary'] = '主武器',
	['Prime'] = 'Prime',
	['Purple'] = '紫色',
	['quake'] = '地震',
	['Rain'] = '雨',
	['random'] = '随机',
	['Redshift'] = '红移',
	['Reload'] = '装填',
	['ribbon'] = '丝带',
	['RightFoot'] = '右脚',
	['RightHand'] = '右手',
	['RightLowerArm'] = '右前臂',
	['RightLowerLeg'] = '右小腿',
	['RightUpperArm'] = '右上臂',
	['RightUpperLeg'] = '右大腿',
	['riot shield'] = '防暴盾',
	['rust'] = 'Rust',
	['Sandbox'] = '沙盒',
	['Satchel'] = '炸药包',
	['secondary'] = '副武器',
	['ShadowMap'] = '阴影贴图',
	['Shoot'] = '射击',
	['Shooting Range'] = '靶场',
	['Silent Aim'] = '静默自瞄',
	['Skin'] = '皮肤',
	['Sliding'] = '滑铲',
	['Smoke Grenade'] = '烟雾弹',
	['smoked'] = '烟雾',
	['Snow'] = '雪',
	['sphere'] = '球体',
	['spin'] = '旋转',
	['spiral'] = '螺旋',
	['Splash'] = '水花',
	['Sprint'] = '奔跑',
	['starlight'] = '星光',
	['stars'] = '星光',
	['Station'] = '车站',
	['steve'] = 'Steve',
	['Studio'] = '摄影棚',
	['Subspace Tripmine'] = '次元地雷',
	['Sway'] = '摇摆',
	['swirl'] = '旋涡',
	['target'] = '目标',
	['Throw'] = '投掷',
	['Time'] = '时间',
	['Top'] = '顶部',
	['tornado'] = '龙卷风',
	['Touch'] = '触屏',
	['triangles'] = '三角',
	['twilight'] = '暮光',
	['Twilight'] = '暮光',
	['UpperTorso'] = '上躯干',
	['Vaporwave'] = '蒸汽波',
	['Village'] = '村庄',
	['void'] = '虚空',
	['Voxel'] = '体素',
	['wall'] = '墙体',
	['Weapon Crate'] = '武器箱',
	['Westown'] = '西镇',
	['whirl'] = '漩涡',
	['wind'] = '风',
	['windows xp'] = 'Windows XP',
	['wire'] = '电线',
	['Wrap'] = '挂件',
	['zen'] = '禅',
}
local WXHUB_Themes = {
	['Black'] = '黑色',
	['Cyan'] = '青色',
	['Grape'] = '葡萄',
	['Ice'] = '冰蓝',
	['Lavender'] = '薰衣草',
	['Lime'] = '青柠',
	['Mint'] = '薄荷',
	['Ocean'] = '海洋',
	['Orange'] = '橙色',
	['Pink'] = '粉色',
	['Sunset'] = '日落',
	['Synthwave'] = '合成波',
	['White'] = '白色',
	['Yellow'] = '黄色',
	['默认'] = '默认',
}


--==== WX HUB 界面兼容层：YZ（Obsidian）界面 → 原 Eteritum 控件接口 ====--
-- 说明：
--   * 所有 WX HUB 功能回调保持原样，只替换其窗口 / 控件 / 配置 / 主题层；
--   * 控件名称、分组、下拉选项与提示由下方中文表统一翻译；
--   * 仍保留旧库给 WX HUB 功能代码使用的少量接口（连接、卸载、HUD 实例等）。

local WXHUB_Folder = 'wxnb/wxhub'

local function WXHUB_Localize(text)
	if type(text) == 'string' then
		return WXHUB_Labels[text] or text
	end

	return text
end

local function WXHUB_OptionLabel(value)
	if type(value) == 'string' then
		return WXHUB_OptionLabels[value] or value
	end

	return value
end

-- 下拉选项：值保持英文，界面显示中文，回调仍拿到原值。
local function WXHUB_BuildOptionLabels(values)
	if type(values) ~= 'table' then
		return nil
	end

	local labels, any = {}, false

	for _, value in ipairs(values) do
		if type(value) == 'string' and WXHUB_OptionLabels[value] then
			labels[value] = WXHUB_OptionLabels[value]
			any = true
		end
	end

	return any and labels or nil
end

local function WXHUB_EnsureFolder(path)
	if not (isfolder and makefolder) then
		return false
	end

	local ok = pcall(function()
		local built = ''

		for part in tostring(path):gmatch('[^/]+') do
			built = (built == '' and part) or (built .. '/' .. part)

			if not isfolder(built) then
				makefolder(built)
			end
		end
	end)

	return ok
end

local function WXHUB_NewScreenGui(name, displayOrder, parent)
	local gui = Instance.new('ScreenGui')

	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = displayOrder or 0

	local ok = pcall(function()
		gui.Parent = parent
	end)

	if not ok then
		local ok2 = pcall(function()
			gui.Parent = game:GetService('CoreGui')
		end)

		if not ok2 then
			pcall(function()
				gui.Parent = game:GetService('Players').LocalPlayer:FindFirstChildOfClass('PlayerGui')
			end)
		end
	end

	return gui
end

-- 保留 WX HUB 原有资源目录，并准备 YZ 配置目录。
for _, path in ipairs({
	'Eteritum',
	'Eteritum/Assets',
	'Eteritum/Configs',
	'Eteritum/customwrap',
	'Eteritum/customcharm',
	WXHUB_Folder,
	WXHUB_Folder .. '/config',
}) do
	WXHUB_EnsureFolder(path)
end

local function WXHUB_GetGuiParent()
	if gethui then
		local ok, gui = pcall(gethui)

		if ok and typeof(gui) == 'Instance' then
			return gui
		end
	end

	local ok, gui = pcall(function()
		return game:GetService('CoreGui')
	end)

	if ok and typeof(gui) == 'Instance' then
		return gui
	end

	return game:GetService('Players').LocalPlayer:FindFirstChildOfClass('PlayerGui') or game:GetService('CoreGui')
end

local WXHUB_LegacyGui = WXHUB_NewScreenGui('WXHUB_HUD', 997, WXHUB_GetGuiParent())

local Library = {
	Directory = 'Eteritum',
	Folders = {
		Assets = '/Assets',
		Configs = '/Configs',
		CustomWraps = '/customwrap',
		CustomCharms = '/customcharm',
	},

	Flags = {},
	SetFlags = {},
	Options = {},
	Connections = {},
	OnUnload = {},
	Unloaded = false,
	Open = true,

	FontSize = 12,
	Font = Font.new('rbxasset://fonts/families/GothamSSm.json', Enum.FontWeight.Regular, Enum.FontStyle.Normal),
	BoldFont = Font.new('rbxasset://fonts/families/GothamSSm.json', Enum.FontWeight.Bold, Enum.FontStyle.Normal),

	Theme = {},
	Alpha = {},

	MenuKey = Enum.KeyCode.K,
	MenuKeybind = 'K',

	Holder = {
		Instance = WXHUB_LegacyGui,
	},

	_WXHUB = true,
}

Library.__index = Library

local WXHUB_Theme = setmetatable({}, {
	__index = function(_, key)
		return rawget(Library.Theme, key)
	end,
})

--==================================================================
-- 旧库兼容：字体列表 / 自定义字体加载（WX HUB 的 ESP、投掷物透视会用到）
--==================================================================
getgenv().font_indexes = { 'ProggyClean', 'Tahoma', 'Verdana', 'SmallestPixel', 'ProggyTiny', 'Minecraftia', 'Tahoma Bold' }

local WXHUB_FontFiles = {
	ProggyClean = 'ProggyClean.ttf',
	Tahoma = 'fs-tahoma-8px.ttf',
	Verdana = 'Verdana-Font.ttf',
	SmallestPixel = 'smallest_pixel-7.ttf',
	ProggyTiny = 'ProggyTiny.ttf',
	Minecraftia = 'Minecraftia-Regular.ttf',
	['Tahoma Bold'] = 'tahoma_bold.ttf',
}

getgenv().fonts = setmetatable({}, {
	__index = function()
		return Library.Font
	end,
})

task.spawn(function()
	if not (isfolder and makefolder and isfile and writefile and getcustomasset) then
		return
	end

	WXHUB_EnsureFolder('eteritum/rivals/fonts')

	for name, file in pairs(WXHUB_FontFiles) do
		local ttfPath = 'eteritum/rivals/fonts/' .. file
		local fontPath = 'eteritum/rivals/fonts/' .. name .. '.font'

		if not isfile(ttfPath) then
			local ok, data = pcall(game.HttpGet, game, 'https://github.com/i77lhm/storage/raw/refs/heads/main/fonts/' .. file)

			if not (ok and type(data) == 'string' and #data > 0) then
				continue
			end

			pcall(writefile, ttfPath, data)
		end

		local okAsset, assetId = pcall(getcustomasset, ttfPath)

		if not (okAsset and type(assetId) == 'string' and assetId ~= '') then
			continue
		end

		local data = {
			name = name,
			faces = {
				{
					name = 'Normal',
					weight = 400,
					style = 'Normal',
					assetId = assetId,
				},
			},
		}

		pcall(writefile, fontPath, game:GetService('HttpService'):JSONEncode(data))

		local okFont, font = pcall(function()
			return Font.new(getcustomasset(fontPath), Enum.FontWeight.Regular, Enum.FontStyle.Normal)
		end)

		if okFont and font then
			getgenv().fonts[name] = font
		end
	end
end)

--==================================================================
-- 主题：YZ 主题 → 旧库 Theme 字段（用于 WX HUB 自带的目标 HUD）
--==================================================================
local WXHUB_LegacyWrappers = setmetatable({}, { __mode = 'k' })

local function WXHUB_SetThemeKey(key, value)
	if value == nil then
		return
	end

	Library.Theme[key] = value
end

local function WXHUB_SyncLegacyTheme()
	local scheme = ObsidianLibrary.Scheme or {}

	local background = scheme.BackgroundColor or Color3.fromRGB(15, 15, 15)
	local main = scheme.MainColor or Color3.fromRGB(25, 25, 25)
	local accent = scheme.AccentColor or Color3.fromRGB(125, 85, 255)
	local font = scheme.FontColor or Color3.fromRGB(255, 255, 255)
	local outline = scheme.OutlineColor or Color3.fromRGB(40, 40, 40)

	WXHUB_SetThemeKey('Background', background)
	WXHUB_SetThemeKey('Window', background)
	WXHUB_SetThemeKey('Frame', background)
	WXHUB_SetThemeKey('Content', main)
	WXHUB_SetThemeKey('Section', main)
	WXHUB_SetThemeKey('Inline', main:Lerp(background, 0.45))
	WXHUB_SetThemeKey('Accent', accent)
	WXHUB_SetThemeKey('Primary', accent)
	WXHUB_SetThemeKey('Glow', accent)
	WXHUB_SetThemeKey('Text', font)
	WXHUB_SetThemeKey('TextOutline', Color3.new(0, 0, 0))
	WXHUB_SetThemeKey('Inactive Text', font:Lerp(main, 0.45))
	WXHUB_SetThemeKey('Hovered Element', main:Lerp(accent, 0.18))
	WXHUB_SetThemeKey('Outline 1', outline)
	WXHUB_SetThemeKey('Outline 2', outline:Lerp(background, 0.25))
	WXHUB_SetThemeKey('Outline 3', outline:Lerp(background, 0.50))
	WXHUB_SetThemeKey('Outline 4', outline:Lerp(background, 0.70))
	WXHUB_SetThemeKey('Border', outline)
	WXHUB_SetThemeKey('First Contrast', outline)
	WXHUB_SetThemeKey('Second Contrast', outline:Lerp(background, 0.50))

	for wrapper in pairs(WXHUB_LegacyWrappers) do
		if wrapper.Instance and wrapper.Instance.Parent then
			for prop, key in pairs(wrapper.ThemeMap or {}) do
				local color = Library.Theme[key]

				if typeof(color) == 'Color3' then
					pcall(function()
						wrapper.Instance[prop] = color
					end)
				end
			end
		end
	end
end

ObsidianUI.AddThemeHook(function()
	WXHUB_SyncLegacyTheme()
end)

--==================================================================
-- 旧库兼容：用于 WX HUB 目标 HUD 的实例工厂（只处理 HUD 用到的接口）
--==================================================================
local function WXHUB_WrapInstance(instance)
	local wrapper = {
		Instance = instance,
		ThemeMap = {},
	}

	function wrapper:AddToTheme(map)
		if type(map) == 'table' then
			for prop, key in pairs(map) do
				self.ThemeMap[prop] = key

				local color = Library.Theme[key]

				if typeof(color) == 'Color3' then
					pcall(function()
						self.Instance[prop] = color
					end)
				end
			end
		end

		WXHUB_LegacyWrappers[self] = true

		return self
	end

	function wrapper:Connect(signal, callback)
		return self.Instance[signal]:Connect(callback)
	end

	function wrapper:Destroy()
		pcall(function()
			self.Instance:Destroy()
		end)
	end

	return wrapper
end

function Library:Create(className, properties)
	local instance = Instance.new(className)

	if type(properties) == 'table' then
		for key, value in pairs(properties) do
			if key == 'Parent' and typeof(value) == 'table' and value.Instance then
				value = value.Instance
			end

			if key ~= 'Parent' then
				pcall(function()
					instance[key] = value
				end)
			end
		end

		if properties.Parent then
			local parent = properties.Parent

			if typeof(parent) == 'table' and parent.Instance then
				parent = parent.Instance
			end

			pcall(function()
				instance.Parent = parent
			end)
		end
	end

	return WXHUB_WrapInstance(instance)
end

--==================================================================
-- 连接 / 卸载
--==================================================================
function Library:Connect(signal, callback)
	local connection = signal:Connect(callback)

	self.Connections[#self.Connections + 1] = connection

	return connection
end

function Library:AddCleanup(callback)
	if type(callback) == 'function' then
		self.OnUnload[#self.OnUnload + 1] = callback
	end
end

function Library:Unload()
	if self.Unloaded then
		return
	end

	self.Unloaded = true

	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end

	self.Connections = {}

	for index = #self.OnUnload, 1, -1 do
		pcall(self.OnUnload[index])
	end

	self.OnUnload = {}

	if self._TargetWindow and self._TargetWindow.Destroy then
		pcall(function()
			self._TargetWindow:Destroy()
		end)
	end

	pcall(function()
		WXHUB_LegacyGui:Destroy()
	end)

	pcall(function()
		if ObsidianUI and ObsidianUI.Window and ObsidianUI.Window.Unload then
			ObsidianUI.Window:Unload()
		end
	end)

	if getgenv().Library == self then
		getgenv().Library = nil
	end
end

Library.Exit = Library.Unload

function Library:Notify(message, duration)
	local ok, result = pcall(function()
		if type(message) == 'table' then
			return ObsidianUI.Window:Notify(message)
		end

		return ObsidianUI.Library:Notify(tostring(message), tonumber(duration) or 4)
	end)

	return ok and result or nil
end

Library.ToastAnchor = 'Bottom'

function Library:SetToggleKey(key)
	if typeof(key) == 'EnumItem' then
		self.MenuKey = key
		self.MenuKeybind = key.Name

		pcall(function()
			ObsidianUI.Library.ToggleKeybind = key
		end)
	end
end

function Library:SetGlow() end

-- 旧库的“水印 / 按键列表”接口，稍后在窗口创建后提供。
function Library:Watermark(name)
	if Library._BuildWatermark then
		return Library._BuildWatermark(name)
	end

	return {
		Toggle = function() end,
		SetFields = function() end,
		SetText = function() end,
		SetVisibility = function() end,
	}
end

function Library:KeybindList()
	if Library._BuildKeybindList then
		return Library._BuildKeybindList()
	end

	return {
		Toggle = function() end,
		SetVisibility = function() end,
	}
end

function Library:ToastAnchorList()
	return { 'Top', 'Center', 'Bottom' }
end

function Library:SetToastAnchor() end


--==================================================================
-- 目标窗口 / 标签页 / 分组 / 控件桥接
--==================================================================
local WXHUB_KeybindEntries = {}
local WXHUB_ToggleEntries = {}
local WXHUB_UniqueIndex = 0
local WXHUB_TargetTabs = {}
local WXHUB_YZTabs = {}
local WXHUB_TargetWindow
local WXHUB_CurrentConfig
local WXHUB_BuildCosmeticPanel
local WXHUB_BuildFeatureList
local WXHUB_LoadConfig
local WXHUB_SaveConfig

local WXHUB_SubPageDest = {
	World = 'world',
	Character = 'move',
	Loadout = 'move',
}

local WXHUB_ExtraSectionIcons = {
	['静默自瞄'] = 'crosshair',
	['自瞄'] = 'target',
	['自动扳机'] = 'crosshair',
	['甩枪'] = 'mouse-pointer',
	['狂暴自瞄'] = 'flame',
	['目标 HUD'] = 'scan-eye',
	['透视'] = 'eye',
	['辅助透视'] = 'radar',
	['环境属性'] = 'sliders',
	['视觉效果'] = 'sparkles',
	['天气'] = 'cloud',
	['本地'] = 'sparkles',
	['禁用动画'] = 'ban',
	['命中效果'] = 'sparkles',
	['命中提示'] = 'message-square',
	['子弹轨迹'] = 'route',
	['光环'] = 'wand-sparkles',
	['画面比例'] = 'rectangle-horizontal',
	['第一人称'] = 'monitor',
	['材质透视'] = 'layers',
	['材质'] = 'palette',
	['线框'] = 'grid-3x3',
	['偏移'] = 'move',
	['覆盖武器状态'] = 'badge',
	['角色'] = 'user-round',
	['移动'] = 'move',
	['数值修改'] = 'sliders-horizontal',
	['动画播放器'] = 'clapperboard',
	['反自瞄'] = 'shield',
	['配装'] = 'backpack',
	['自动禁用武器'] = 'ban',
	['自动禁用地图'] = 'map',
	['自动配装'] = 'package',
	['音效'] = 'volume-2',
	['命中音效'] = 'volume-1',
	['射击音效'] = 'volume-2',
	['枪械修改'] = 'wrench',
	['射击'] = 'flame',
	['刀具'] = 'sword',
	['换弹'] = 'refresh-cw',
	['冷却'] = 'timer',
	['切换武器'] = 'repeat',
	['击杀'] = 'skull',
	['击杀提示'] = 'bell',
	['击杀音效'] = 'volume-2',
	['漏洞利用'] = 'bug',
	['杂项功能'] = 'boxes',
	['第三人称'] = 'camera',
	['地雷触发'] = 'bomb',
	['自动拾取'] = 'hand',
	['伪装'] = 'flip-horizontal',
	['资料'] = 'user',
	['设备'] = 'smartphone',
	['头像'] = 'image',
	['背包伪装'] = 'backpack',
	['菜单'] = 'menu',
	['界面'] = 'layout-dashboard',
	['配置'] = 'save',
	['配色'] = 'palette',
	['自定义'] = 'pencil',
	['外观'] = 'palette',
	['浏览'] = 'layout-grid',
	['随机与重置'] = 'shuffle',
	['自定义资产'] = 'folder-open',
}

local function WXHUB_NewId(prefix)
	WXHUB_UniqueIndex = WXHUB_UniqueIndex + 1

	return tostring(prefix or 'WXHUB') .. '_' .. tostring(WXHUB_UniqueIndex)
end

local function WXHUB_SideNumber(side)
	if side == 'Left' or side == 'left' or side == 1 then
		return 1
	elseif side == 'Right' or side == 'right' or side == 2 then
		return 2
	end

	return nil
end

local function WXHUB_NormalizeKey(value)
	if typeof(value) == 'EnumItem' then
		return value.Name
	end

	if type(value) == 'string' then
		local name = value:match('([^%.]+)$')

		return name or value
	end

	return 'E'
end

local function WXHUB_KeyModeLabel(mode)
	if mode == 'Hold' then
		return '按住'
	elseif mode == 'Always' then
		return '始终'
	end

	return '开关'
end

local WXHUB_UIErrorSeen = {}
local WXHUB_UIErrorShown = 0

-- 单个界面控件/面板失败时只记录并用占位对象继续，避免中断后续所有 WX HUB 控件创建。
local function WXHUB_UIError(scope, err)
	local message = '[WX HUB] ' .. tostring(scope) .. '创建失败：' .. tostring(err)

	if WXHUB_UIErrorSeen[message] then
		return
	end

	WXHUB_UIErrorSeen[message] = true
	warn(message)

	local history = getgenv().WXHUB_UI_ERRORS

	if type(history) ~= 'table' then
		history = {}
		getgenv().WXHUB_UI_ERRORS = history
	end

	table.insert(history, message)

	if WXHUB_UIErrorShown < 3 then
		WXHUB_UIErrorShown = WXHUB_UIErrorShown + 1

		pcall(function()
			if Library and Library.Notify then
				Library:Notify('界面异常（' .. tostring(scope) .. '）：' .. tostring(err):sub(1, 180), 8)
			end
		end)
	end
end

local function WXHUB_UiStub(kind, title, flag)
	local function noop() end
	local element = {
		__type = kind,
		Title = title,
		Flag = flag,
		Value = false,
		Toggled = false,
		Mode = 'Toggle',
		Object = {
			Toggled = false,
			Mode = 'Toggle',
			Value = 'None',
			Modifiers = {},
			GetState = function()
				return false
			end,
		},
		Instance = {
			Visible = false,
		},
	}

	function element:Set(value)
		self.Value = value
	end

	function element:Get()
		return self.Value
	end

	function element:SetValue(value)
		self:Set(value)
	end

	function element:SetMode(mode)
		self.Mode = mode or self.Mode or 'Toggle'
	end

	function element:SyncMode()
		return self.Mode
	end

	function element:SetKey(key)
		self.Value = tostring(key or 'None')
	end

	function element:AddToTheme()
		return self
	end

	function element:Refresh() end
	function element:Select() end
	function element:Destroy() end
	function element:SetText() end

	setmetatable(element, {
		__index = function(_, key)
			if key == 'ElementFrame' or key == 'Label' then
				return nil
			end

			return noop
		end,
	})

	return element
end

local function WXHUB_ReadWindowSize()
	local width, height = 960, 600
	local path = WXHUB_Folder .. '/window.json'

	pcall(function()
		if isfile and isfile(path) then
			local data = game:GetService('HttpService'):JSONDecode(readfile(path))

			if tonumber(data.w) and tonumber(data.h) then
				width = math.max(tonumber(data.w), 480)
				height = math.max(tonumber(data.h), 300)
			end
		end
	end)

	return UDim2.fromOffset(width, height)
end

-- 目标按键绑定：使用 Obsidian 的键盘选择器只负责“选键”，
-- 实际开关 / 按住 / 始终状态机按 WX HUB 原语义在这里处理，
-- 这样原 UI 的三种模式仍可通过右键选择，并保持原本的回调参数。
local function WXHUB_AddKeybind(box, info, parentToggle)
	info = info or {}

	local title = WXHUB_Localize(info.Name or info.Title or '按键')
	local flag = info.Flag or info.flag
	local targetMode = info.Mode or info.mode or 'Toggle'

	if targetMode ~= 'Toggle' and targetMode ~= 'Hold' and targetMode ~= 'Always' then
		targetMode = 'Toggle'
	end

	local defaultKey = info.Default or info.default or Enum.KeyCode.E
	local id = WXHUB_NewId(flag or 'Key')
	local targetCallback = info.Callback
	local element

	local function fire(state)
		if not element then
			return
		end

		state = state == true
		element.Toggled = state

		if element.Object then
			element.Object.Toggled = state
		end

		if type(targetCallback) == 'function' then
			local ok, err = pcall(targetCallback, state)

			if not ok then
				warn('[WX HUB] 按键回调失败 [' .. title .. '] ' .. tostring(err))
			end
		end
	end

	local label, picker
	local ok, err = pcall(function()
		label = box:AddLabel({ Text = title })

		if label then
			picker = label:AddKeyPicker(id, {
				Text = title,
				Default = WXHUB_NormalizeKey(defaultKey),
				Mode = targetMode,
				Modes = { 'Toggle', 'Hold', 'Always' },
				SyncToggleState = false,
				-- 只负责选键；状态机由下面的 UIS 监听按 WX HUB 语义驱动。
				Callback = function() end,
				ChangedCallback = function(keycode)
					local name = 'None'

					if keycode ~= nil then
						name = typeof(keycode) == 'EnumItem' and keycode.Name or tostring(keycode)
					end

					if element then
						element.Value = name
						element._downKey = nil
						element._changedAt = os.clock()

						if type(info.Changed) == 'function' then
							pcall(info.Changed, name)
						end
					end
				end,
			})
		end
	end)

	if not (ok and picker) then
		WXHUB_UIError('按键「' .. title .. '」', err)

		local stub = WXHUB_UiStub('TargetKeybind', title, flag)

		stub.Value = WXHUB_NormalizeKey(defaultKey)
		stub.Mode = targetMode

		if info.NoList ~= true then
			WXHUB_KeybindEntries[#WXHUB_KeybindEntries + 1] = {
				title = title,
				element = stub,
				parentToggle = parentToggle,
				mode = targetMode,
			}
		end

		return stub
	end

	element = {
		__type = 'TargetKeybind',
		Title = title,
		Flag = flag,
		Value = WXHUB_NormalizeKey(defaultKey),
		Mode = targetMode,
		Toggled = false,
		ParentToggle = parentToggle,
		Object = picker,
		Label = label,
		_downKey = nil,
		_changedAt = 0,
	}

	local userInput = game:GetService('UserInputService')
	local obsidian = ObsidianUI.Library

	local function validMode(mode)
		return mode == 'Toggle' or mode == 'Hold' or mode == 'Always'
	end

	local function getMode()
		local mode = picker.Mode

		if validMode(mode) then
			element.Mode = mode
			return mode
		end

		return element.Mode or 'Toggle'
	end

	local function getKey()
		return tostring(picker.Value or 'None')
	end

	local function matchesInput(input)
		local key = getKey()

		if key == '' or key == 'None' or key == 'Unknown' then
			return false
		end

		if input.UserInputType == Enum.UserInputType.Keyboard then
			return input.KeyCode.Name == (key:match('([^%.]+)$') or key)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			return key == 'MB1'
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			return key == 'MB2'
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			return key == 'MB3'
		end

		return false
	end

	local function canUseKey()
		if element._downKey then
			return false
		end

		if parentToggle and parentToggle.Value ~= true then
			return false
		end

		if obsidian and obsidian.IsPicking then
			return false
		end

		if userInput:GetFocusedTextBox() then
			return false
		end

		if os.clock() - (element._changedAt or 0) < 0.15 then
			return false
		end

		return true
	end

	Library:Connect(userInput.InputBegan, function(input, processed)
		if processed or not matchesInput(input) or not canUseKey() then
			return
		end

		local mode = getMode()
		local key = getKey()

		element._downKey = key

		if mode == 'Toggle' then
			fire(not (element.Toggled == true))
		elseif mode == 'Hold' or mode == 'Always' then
			fire(true)
		end
	end)

	Library:Connect(userInput.InputEnded, function(input)
		if not matchesInput(input) then
			return
		end

		local key = getKey()

		if element._downKey ~= key then
			return
		end

		element._downKey = nil

		local mode = getMode()

		if mode == 'Hold' then
			fire(false)
		elseif mode == 'Always' then
			-- 原 WX HUB 在 Always 模式下松开按键也会保留开启状态。
			fire(true)
		end
	end)

	function element:SyncMode()
		if picker and validMode(picker.Mode) and picker.Mode ~= self.Mode then
			self.Mode = picker.Mode

			if type(targetCallback) == 'function' then
				pcall(targetCallback, self.Toggled == true)
			end
		end

		return self.Mode
	end

	function element:SetMode(mode)
		if not validMode(mode) then
			return
		end

		self.Mode = mode

		pcall(function()
			picker:SetValue({
				picker.Value or 'None',
				mode,
				picker.Modifiers or {},
			})
		end)

		if type(targetCallback) == 'function' then
			pcall(targetCallback, self.Toggled == true)
		end
	end

	function element:Set(value)
		local key, newMode

		if type(value) == 'table' then
			key = value.key or value.Key or value.value or value[1]
			newMode = value.mode or value.Mode or value[2]
		elseif typeof(value) == 'EnumItem' then
			key = value.Name
		elseif type(value) == 'string' then
			key = value
		end

		if type(newMode) == 'string' and validMode(newMode) then
			self.Mode = newMode
		end

		if key ~= nil then
			key = WXHUB_NormalizeKey(key)
			self.Value = key

			pcall(function()
				picker:SetValue({
					key,
					validMode(self.Mode) and self.Mode or picker.Mode,
					picker.Modifiers or {},
				})
			end)
		end

		if picker and validMode(picker.Mode) then
			self.Mode = picker.Mode
		end
	end

	function element:Get()
		return self.Value
	end

	function element:SetKey(key)
		self:Set(key)
	end

	function element:Destroy()
		pcall(function()
			if picker then
				picker:Destroy()
			end
			if label then
				label:Destroy()
			end
		end)
	end

	if flag then
		ObsidianUI.RegisterFlag(flag, element)
	end

	if info.NoList ~= true then
		WXHUB_KeybindEntries[#WXHUB_KeybindEntries + 1] = {
			title = title,
			element = element,
			parentToggle = parentToggle,
			mode = targetMode,
		}
	end

	return element
end

do
	local parser = ObsidianUI.ConfigManager.Parser

	parser.TargetKeybind = {
		Save = function(element)
			local mode = element.Mode

			if element.Object and element.Object.Mode then
				mode = element.Object.Mode
			end

			return {
				__type = 'TargetKeybind',
				value = tostring(element.Value or 'E'),
				mode = tostring(mode or 'Toggle'),
			}
		end,
		Load = function(element, data)
			element:Set({
				key = data.value,
				mode = data.mode,
			})
		end,
	}
end

-- 目标页 / 标签页代理。
local WXHUB_TabMethods = {}
local WXHUB_PageMethods = {}
local WXHUB_SectionMethods = {}
local WXHUB_Section = {}
WXHUB_Section.__index = WXHUB_Section

local function WXHUB_CurrentYzTab(tab)
	return tab and tab.YZ
end

local function WXHUB_GetOrCreateGroupbox(section)
	local existing = rawget(section, '_box')

	if existing and not existing.Destroyed then
		return existing
	end

	local yz = section._yz

	if not yz or not yz.Raw then
		return nil
	end

	local title = section._name

	if type(title) ~= 'string' or title == '' then
		title = '选项'
	end

	title = WXHUB_Localize(title)

	local side = WXHUB_SideNumber(section._side)

	if not side then
		section._counts = section._counts or { 0, 0 }

		side = (section._counts[1] <= section._counts[2]) and 1 or 2
	end

	section._counts = section._counts or { 0, 0 }
	section._counts[side] = section._counts[side] + 1

	local icon = WXHUB_ExtraSectionIcons[title] or (ObsidianUI.SectionIcons and ObsidianUI.SectionIcons[title])

	local ok, box = pcall(function()
		return yz.Raw:AddGroupbox({
			Name = title,
			IconName = icon,
			Side = side,
		})
	end)

	if ok then
		rawset(section, '_box', box)

		return box
	end

	WXHUB_UIError('分组「' .. tostring(title) .. '」', box)

	return nil
end

-- 调用分组时再用 pcall 包一层，避免任何异常在参数求值阶段中断整个界面构建。
local function WXHUB_SafeBox(section)
	local ok, box = pcall(function()
		return section:_GetBox()
	end)

	if not ok then
		WXHUB_UIError('分组', box)

		return nil
	end

	return box
end

local function WXHUB_NewSection(tab, info, destKey, customTitle)
	info = info or {}

	local side = info.Side or info.side

	if side == nil and tab and tab._side then
		side = tab._side
	end

	local section = setmetatable({
		_tab = tab,
		_yz = tab and tab.YZ,
		_destKey = destKey or (tab and tab._destKey),
		_name = customTitle or info.Name or info.name,
		_side = side,
		_box = nil,
		_counts = tab and tab._counts,
	}, WXHUB_Section)

	return section
end

local function WXHUB_AddToggle(section, info, tab)
	local title = WXHUB_Localize(info.Name or info.Title or '开关')
	local expected = info.Default == true or info.Value == true
	local ok, result = pcall(ObsidianUI.Add.Toggle, WXHUB_SafeBox(section), {
		Title = title,
		Flag = info.Flag or info.flag,
		Value = expected,
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('开关「' .. title .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Toggle', title, info.Flag or info.flag)
		element.Value = expected
		element.Toggled = expected
	else
		element.Title = title
	end

	element.SetValue = function(self, value)
		self:Set(value)
	end

	element.Keybind = function(self, keybindInfo)
		keybindInfo = keybindInfo or {}

		local ok, keybind = pcall(WXHUB_AddKeybind, WXHUB_SafeBox(section), keybindInfo, self)

		if not ok or not keybind then
			local keyTitle = WXHUB_Localize(keybindInfo.Name or keybindInfo.Title or '按键')
			WXHUB_UIError('按键「' .. keyTitle .. '」', ok and '未返回控件' or keybind)
			keybind = WXHUB_UiStub('TargetKeybind', keyTitle, keybindInfo.Flag or keybindInfo.flag)
			keybind.Value = WXHUB_NormalizeKey(keybindInfo.Default or Enum.KeyCode.E)
		end

		return keybind
	end

	element.Colorpicker = function(self, colorInfo)
		colorInfo = colorInfo or {}

		return section:Colorpicker({
			Name = colorInfo.Name or colorInfo.Title or title,
			Flag = colorInfo.Flag,
			Default = colorInfo.Default or Color3.new(1, 1, 1),
			Alpha = colorInfo.Alpha,
			Callback = colorInfo.Callback,
			Desc = colorInfo.Desc,
		})
	end

	WXHUB_ToggleEntries[#WXHUB_ToggleEntries + 1] = {
		title = title,
		element = element,
	}

	return element
end

function WXHUB_Section:Toggle(info)
	return WXHUB_AddToggle(self, info or {}, self._tab)
end

function WXHUB_Section:Checkbox(info)
	return self:Toggle(info)
end

function WXHUB_Section:Slider(info)
	info = info or {}

	local value = type(info.Value) == 'table' and info.Value or {}
	local min = tonumber(info.Min or value.Min) or 0
	local max = tonumber(info.Max or value.Max) or 100
	local default = tonumber(info.Default or value.Default) or min
	local step = tonumber(info.Increment or info.Step)

	if not step and tonumber(info.Decimals) then
		step = 10 ^ (-math.max(0, math.min(6, math.floor(tonumber(info.Decimals)))))
	end

	local title = WXHUB_Localize(info.Name or info.Title or '滑块')
	local ok, result = pcall(ObsidianUI.Add.Slider, WXHUB_SafeBox(self), {
		Title = title,
		Flag = info.Flag or info.flag,
		Value = {
			Min = min,
			Max = max,
			Default = default,
		},
		Step = step,
		Prefix = info.Prefix or '',
		Suffix = info.Suffix or '',
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('滑块「' .. title .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Slider', title, info.Flag or info.flag)
		element.Value = default
	else
		element.Title = title
	end

	element.SetValue = function(self, v)
		self:Set(v)
	end

	return element
end

function WXHUB_Section:Dropdown(info)
	info = info or {}

	local values = type(info.Items) == 'table' and info.Items or {}
	local title = WXHUB_Localize(info.Name or info.Title or '下拉框')
	local labels = type(info.Labels) == 'table' and info.Labels or WXHUB_BuildOptionLabels(values)

	local ok, result = pcall(ObsidianUI.Add.Dropdown, WXHUB_SafeBox(self), {
		Title = title,
		Flag = info.Flag or info.flag,
		Values = values,
		Labels = labels,
		Value = info.Default,
		Multi = info.Multi == true,
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('下拉框「' .. title .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Dropdown', title, info.Flag or info.flag)
		element.Value = info.Default
	else
		element.Title = title
	end

	element.SetValue = function(self, v)
		self:Set(v)
	end
	element.SetItems = function(self, newValues)
		self:Refresh(newValues or {})
	end

	return element
end

function WXHUB_Section:Button(info)
	info = info or {}

	local title = WXHUB_Localize(info.Name or info.Title or '按钮')
	local sub = info.Sub

	if type(sub) == 'table' then
		sub = {
			Name = WXHUB_Localize(sub.Name or sub.Title or '次要操作'),
			Callback = sub.Callback,
		}
	end

	local ok, result = pcall(ObsidianUI.Add.Button, WXHUB_SafeBox(self), {
		Title = title,
		Flag = info.Flag or info.flag,
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
		Sub = sub,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('按钮「' .. title .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Button', title, info.Flag or info.flag)
	else
		element.Title = title
	end

	return element
end

function WXHUB_Section:Input(info)
	info = info or {}

	local title = info.Name or info.Title
	local placeholder = info.Placeholder or ''

	if type(title) ~= 'string' or title == '' then
		local candidate = WXHUB_Localize(placeholder)

		if type(candidate) == 'string' and candidate ~= '' and not candidate:find('{', 1, true) then
			title = candidate
		else
			title = '文本'
		end
	end

	local value = info.Default

	if value == nil then
		value = info.Value
	end

	local localizedTitle = WXHUB_Localize(title)
	local ok, result = pcall(ObsidianUI.Add.Input, WXHUB_SafeBox(self), {
		Title = localizedTitle,
		Flag = info.Flag or info.flag,
		Value = value == nil and '' or tostring(value),
		Placeholder = WXHUB_Localize(placeholder),
		Finished = info.Finished == true,
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('输入框「' .. localizedTitle .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Input', localizedTitle, info.Flag or info.flag)
		element.Value = value == nil and '' or tostring(value)
	else
		element.Title = localizedTitle
	end

	return element
end

function WXHUB_Section:Textbox(info)
	return self:Input(info)
end

function WXHUB_Section:Colorpicker(info)
	info = info or {}

	local title = WXHUB_Localize(info.Name or info.Title or '颜色')
	local ok, result = pcall(ObsidianUI.Add.Colorpicker, WXHUB_SafeBox(self), {
		Title = title,
		Flag = info.Flag or info.flag,
		Default = info.Default or Color3.new(1, 1, 1),
		Transparency = tonumber(info.Alpha) or 0,
		Desc = WXHUB_Localize(info.Desc or info.Description),
		Callback = info.Callback,
	}, nil)
	local element = result

	if not ok or not element then
		WXHUB_UIError('颜色选择器「' .. title .. '」', ok and '未返回控件' or result)
		element = WXHUB_UiStub('Colorpicker', title, info.Flag or info.flag)
		element.Default = info.Default or Color3.new(1, 1, 1)
	else
		element.Title = title
	end

	return element
end

function WXHUB_Section:Keybind(info)
	info = info or {}

	local ok, element = pcall(WXHUB_AddKeybind, WXHUB_SafeBox(self), info, nil)

	if not ok or not element then
		local title = WXHUB_Localize(info.Name or info.Title or '按键')
		WXHUB_UIError('按键「' .. title .. '」', ok and '未返回控件' or element)
		element = WXHUB_UiStub('TargetKeybind', title, info.Flag or info.flag)
		element.Value = WXHUB_NormalizeKey(info.Default or Enum.KeyCode.E)
	end

	return element
end

function WXHUB_Section:Label(value)
	local title = value
	local info = {}

	if type(value) == 'table' then
		info = value
		title = value.Name or value.Title or ''
	end

	title = WXHUB_Localize(title)

	local box = WXHUB_SafeBox(self)
	local ok, label = pcall(function()
		return box:AddLabel({
			Text = title,
		})
	end)

	if not ok or not label then
		WXHUB_UIError('文本「' .. tostring(title) .. '」', ok and '未返回控件' or label)

		return WXHUB_UiStub('Label', title)
	end

	return label
end

function WXHUB_Section:Group(name)
	return WXHUB_NewSection(self._tab, {
		Side = self._side,
		Name = name,
	}, self._destKey)
end

function WXHUB_Section:Page(name)
	local title

	if type(name) == 'string' and name ~= '' then
		title = WXHUB_Localize(name) .. ' · 自定义'
	else
		title = '自定义'
	end

	return WXHUB_NewSection(self._tab, {
		Side = self._side,
	}, self._destKey, title)
end

function WXHUB_Section:SetTitle(title)
	self._name = title
end

do
	function WXHUB_Section:_GetBox()
		return WXHUB_GetOrCreateGroupbox(self)
	end
end

function WXHUB_Section:Section(info)
	return WXHUB_NewSection(self._tab, info or {}, self._destKey)
end

function WXHUB_TabMethods:Section(info)
	return WXHUB_NewSection(self, info or {}, self._destKey)
end

function WXHUB_TabMethods:NeticSection(info)
	return WXHUB_NewSection(self, info or {}, self._destKey)
end

function WXHUB_TabMethods:SubPage(name)
	local yz = self.YZ
	local dest = self._destKey
	local mapped = WXHUB_SubPageDest[name]

	if mapped then
		dest = mapped
		yz = WXHUB_YZTabs[mapped] or self.YZ
	end

	return setmetatable({
		Name = name,
		YZ = yz,
		_destKey = dest,
		_tab = self,
		_side = nil,
	}, {
		__index = WXHUB_PageMethods,
	})
end

function WXHUB_PageMethods:Section(info)
	return WXHUB_NewSection(self, info or {}, self._destKey)
end

function WXHUB_PageMethods:NeticSection(info)
	return WXHUB_NewSection(self, info or {}, self._destKey)
end

function WXHUB_PageMethods:SubPage(name)
	return WXHUB_TabMethods.SubPage(self, name)
end

function WXHUB_TabMethods:Select()
	if self.YZ and self.YZ.Raw then
		pcall(function()
			self.YZ.Raw:Show()
		end)
	end
end

function WXHUB_TabMethods:SetTitle() end

function WXHUB_TabMethods:CosmeticPanel(ItemLibrary, CosmeticLibrary, Changer)
	if WXHUB_BuildCosmeticPanel then
		return WXHUB_BuildCosmeticPanel(self, ItemLibrary, CosmeticLibrary, Changer)
	end
end

local function WXHUB_CreateTargetTab(targetName, yzTab)
	local tab = setmetatable({
		Name = targetName,
		YZ = yzTab,
		_destKey = yzTab and yzTab._key,
		_counts = { 0, 0 },
		Tabs = {},
	}, {
		__index = WXHUB_TabMethods,
	})

	if targetName and not WXHUB_TargetTabs[targetName] then
		WXHUB_TargetTabs[targetName] = tab
	end

	return tab
end

local function WXHUB_CloseWindow()
	if WXHUB_TargetWindow and WXHUB_TargetWindow.Destroy then
		WXHUB_TargetWindow:Destroy()
	end
end

local function WXHUB_EnsureWindow()
	if WXHUB_TargetWindow then
		return WXHUB_TargetWindow
	end

	local yzWindow = ObsidianUI.Window:CreateWindow({
		Title = 'WX HUB｜RIVALS',
		Author = 'WX HUB · 来自wx制作团队',
		IconSize = 38,
		Folder = WXHUB_Folder,
		Size = WXHUB_ReadWindowSize(),
		MinSize = Vector2.new(480, 300),
		MaxSize = Vector2.new(8192, 8192),
		Theme = '默认',
		ToggleKey = Enum.KeyCode.K,
		HideSearchBar = false,
		ScrollBarEnabled = true,
	})

	if not yzWindow then
		error('[WX HUB] 无法创建 窗口')
	end

	WXHUB_TargetWindow = {
		Raw = yzWindow,
		Tabs = {},
		IsOpen = true,
		Closed = false,
		Destroyed = false,
		Size = yzWindow.Size,
		ConfigManager = ObsidianUI.ConfigManager,
	}

	Library._YZWindow = yzWindow
	Library._TargetWindow = WXHUB_TargetWindow
	Library.MainWindow = WXHUB_TargetWindow
	Library.MainFrame = nil

	function WXHUB_TargetWindow:Tab(name)
		local existing = WXHUB_TargetTabs[name]

		if existing then
			return existing
		end

		local yzTab = nil
		local dest = nil
		local label = name

		if name == 'Ragebot' then
			yzTab = WXHUB_YZTabs.rage
			dest = 'rage'
			label = '狂暴'
		elseif name == 'Legitbot' then
			yzTab = WXHUB_YZTabs.combat
			dest = 'combat'
			label = '战斗'
		elseif name == 'Visuals' then
			yzTab = WXHUB_YZTabs.visual
			dest = 'visual'
			label = '视觉'
		elseif name == 'Misc' then
			yzTab = WXHUB_YZTabs.misc
			dest = 'misc'
			label = '杂项'
		elseif name == 'Weapons' then
			yzTab = WXHUB_YZTabs.combat
			dest = 'combat'
			label = '战斗'
		elseif name == 'Cosmetic' then
			yzTab = WXHUB_YZTabs.cosmetic
			dest = 'cosmetic'
			label = '皮肤'
		elseif name == 'Settings' then
			yzTab = WXHUB_YZTabs.misc
			dest = 'misc'
			label = '杂项'
		end

		yzTab = yzTab or WXHUB_YZTabs.misc

		local tab = WXHUB_CreateTargetTab(name, yzTab)

		tab.Name = name
		tab._destKey = dest
		WXHUB_TargetTabs[name] = tab
		self.Tabs[#self.Tabs + 1] = tab
		tab._label = label

		return tab
	end

	function WXHUB_TargetWindow:Select(name)
		local tab = WXHUB_TargetTabs[name] or self:Tab(name)

		if tab then
			tab:Select()
		end
	end

	function WXHUB_TargetWindow:SetGlow() end

	function WXHUB_TargetWindow:SetBackgroundImage(image)
		pcall(function()
			yzWindow:SetBackgroundImage(image)
		end)
	end

	function WXHUB_TargetWindow:SetBackgroundImageTransparency(value)
		pcall(function()
			yzWindow:SetBackgroundImageTransparency(value)
		end)
	end

	function WXHUB_TargetWindow:SetToggleKey(key)
		Library:SetToggleKey(key)
	end

	function WXHUB_TargetWindow:OnDestroy(callback)
		Library:AddCleanup(callback)
	end

	function WXHUB_TargetWindow:Destroy()
		if self.Destroyed then
			return
		end

		self.Destroyed = true

		pcall(function()
			yzWindow:SetBackgroundImage('')
		end)
	end

	WXHUB_TargetWindow:SetBackgroundImage('https://i.postimg.cc/3wd5nmQj/zhe-feng-bi-zhi-er-ci-yuan-nu-hai-chu-yin-wei-lai.jpg')
	WXHUB_TargetWindow:SetBackgroundImageTransparency(0.72)

	local tabSpecs = {
		{ key = 'combat', title = '战斗', icon = 'target', description = '静默自瞄 / 武器修改' },
		{ key = 'rage', title = '狂暴', icon = 'flame', description = '狂暴自瞄 / 目标 HUD' },
		{ key = 'visual', title = '视觉', icon = 'sparkles', description = '透视 / 命中效果 / 第一人称' },
		{ key = 'move', title = '移动', icon = 'move', description = '角色 / 反自瞄 / 自动配装' },
		{ key = 'world', title = '世界', icon = 'globe', description = '光照 / 天空盒 / 天气' },
		{ key = 'misc', title = '杂项', icon = 'settings', description = '音效 / 击杀 / 伪装 / 设置' },
		{ key = 'cosmetic', title = '皮肤', icon = 'palette', description = '皮肤 / 挂件 / 挂饰 / 击杀特效' },
		{ key = 'skin_setup', title = '皮肤设置', icon = 'sliders-horizontal', description = '自定义资产 / 随机外观' },
		{ key = 'binds', title = '功能列表', icon = 'list', description = '全部按键功能' },
	}

	for _, spec in ipairs(tabSpecs) do
		local yzTab = yzWindow:Tab({
			Title = spec.title,
			Icon = spec.icon,
			Description = spec.description,
		})

		yzTab._key = spec.key
		WXHUB_YZTabs[spec.key] = yzTab
	end

	WXHUB_YZTabs.combat._counts = { 0, 0 }
	WXHUB_YZTabs.rage._counts = { 0, 0 }
	WXHUB_YZTabs.visual._counts = { 0, 0 }
	WXHUB_YZTabs.move._counts = { 0, 0 }
	WXHUB_YZTabs.world._counts = { 0, 0 }
	WXHUB_YZTabs.misc._counts = { 0, 0 }
	WXHUB_YZTabs.cosmetic._counts = { 0, 0 }
	WXHUB_YZTabs.binds._counts = { 0, 0 }

	WXHUB_CreateTargetTab('Ragebot', WXHUB_YZTabs.rage)
	WXHUB_CreateTargetTab('Legitbot', WXHUB_YZTabs.combat)
	WXHUB_CreateTargetTab('Visuals', WXHUB_YZTabs.visual)
	WXHUB_CreateTargetTab('Misc', WXHUB_YZTabs.misc)
	WXHUB_CreateTargetTab('Weapons', WXHUB_YZTabs.combat)
	WXHUB_CreateTargetTab('Cosmetic', WXHUB_YZTabs.cosmetic)
	WXHUB_CreateTargetTab('Settings', WXHUB_YZTabs.misc)

	for _, name in ipairs({ 'Ragebot', 'Legitbot', 'Visuals', 'Misc', 'Weapons', 'Cosmetic', 'Settings' }) do
		WXHUB_TargetWindow.Tabs[#WXHUB_TargetWindow.Tabs + 1] = WXHUB_TargetTabs[name]
	end

	WXHUB_TargetTabs.Ragebot._counts = { 0, 0 }
	WXHUB_TargetTabs.Legitbot._counts = { 0, 0 }
	WXHUB_TargetTabs.Visuals._counts = { 0, 0 }
	WXHUB_TargetTabs.Misc._counts = { 0, 0 }
	WXHUB_TargetTabs.Weapons._counts = { 0, 0 }
	WXHUB_TargetTabs.Cosmetic._counts = { 0, 0 }
	WXHUB_TargetTabs.Settings._counts = { 0, 0 }

	-- YZ 窗口创建后默认没有选中标签页。先直接选中战斗页，
	-- 这样即使后续某一处界面代码报错，窗口也不会只显示标签而内容区全空。
	pcall(function()
		if WXHUB_YZTabs.combat and WXHUB_YZTabs.combat.Raw then
			WXHUB_YZTabs.combat.Raw:Show()
		end
	end)

	pcall(function()
		ObsidianUI.Window:SetTheme('默认')
		WXHUB_SyncLegacyTheme()
	end)

	Library.ConfigManager = ObsidianUI.ConfigManager
	WXHUB_CurrentConfig = ObsidianUI.ConfigManager:CreateConfig('WX HUB')

	local runService = game:GetService('RunService')
	local syncConnection = runService.RenderStepped:Connect(function()
		Library.Open = ObsidianUI.Library.Toggled == true
		WXHUB_TargetWindow.IsOpen = Library.Open
		WXHUB_TargetWindow.Closed = not Library.Open
	end)

	Library.Connections[#Library.Connections + 1] = syncConnection

	return WXHUB_TargetWindow
end

-- 对旧的 WX HUB 调用方式保持兼容：Library:Window({...})。
function Library:Window()
	return WXHUB_EnsureWindow()
end

-- 旧的窗景组件挂载点（在读取到真正的 Library.Theme 前使用安全的默认值）。
for key, value in pairs({
	Background = Color3.fromRGB(15, 15, 15),
	Inline = Color3.fromRGB(22, 22, 22),
	Content = Color3.fromRGB(25, 25, 25),
	Accent = Color3.fromRGB(125, 85, 255),
	Text = Color3.fromRGB(255, 255, 255),
	['Inactive Text'] = Color3.fromRGB(155, 155, 170),
	['Outline 1'] = Color3.fromRGB(40, 40, 40),
	['Outline 2'] = Color3.fromRGB(32, 32, 32),
	['Outline 3'] = Color3.fromRGB(24, 24, 24),
	['Outline 4'] = Color3.fromRGB(18, 18, 18),
}) do
	Library.Theme[key] = value
end

for _, key in ipairs({ 'Glow', 'Window', 'Section', 'First Contrast', 'Second Contrast', 'Outline', 'Border', 'Text Outline' }) do
	Library.Theme[key] = Library.Theme[key] or Library.Theme.Accent
end

-- 旧版 Settings 中可能还会读到的主题字段。
Library.Theme.Window = Library.Theme.Background
Library.Theme.Section = Library.Theme.Content
Library.Theme['First Contrast'] = Library.Theme['Outline 1']
Library.Theme['Second Contrast'] = Library.Theme['Outline 3']
Library.Theme.Outline = Library.Theme['Outline 1']
Library.Theme.Border = Library.Theme['Outline 1']
Library.Theme['Text Outline'] = Color3.new(0, 0, 0)

getgenv().Library = Library


--==================================================================
-- 配置读写（YZ 配置管理器的薄封装）
--==================================================================
local WXHUB_AutoloadPath = WXHUB_Folder .. '/autoload.txt'

local function WXHUB_LegacyConfigPath(name)
	return (Library.Directory .. Library.Folders.Configs):gsub('/+$', '') .. '/' .. tostring(name) .. '.json'
end

local function WXHUB_LegacyConfigNames()
	local names = {}
	local folder = (Library.Directory .. Library.Folders.Configs):gsub('/+$', '')

	if listfiles and isfolder and isfolder(folder) then
		local ok, files = pcall(listfiles, folder)

		if ok and type(files) == 'table' then
			for _, file in ipairs(files) do
				local name = tostring(file):match('([^/\\]+)%.json$')

				if name and name ~= '' then
					names[#names + 1] = name
				end
			end
		end
	end

	return names
end

-- 将旧 Eteritum 配置的裸值转换成 YZ 配置解析器认识的数据。
local function WXHUB_LegacyEntry(element, raw)
	local kind = element and element.__type

	if kind == 'Toggle' then
		if type(raw) == 'boolean' then
			return { __type = 'Toggle', value = raw }
		end
	elseif kind == 'Slider' then
		if type(raw) == 'number' then
			return { __type = 'Slider', value = raw }
		end
	elseif kind == 'Dropdown' then
		if type(raw) == 'string' or type(raw) == 'number' then
			return { __type = 'Dropdown', value = raw }
		elseif type(raw) == 'table' then
			local values = {}
			local isArray = true

			for key in pairs(raw) do
				if type(key) ~= 'number' then
					isArray = false
					break
				end
			end

			if isArray then
				for _, value in ipairs(raw) do
					if type(value) == 'string' then
						values[#values + 1] = value
					end
				end
			else
				for key, value in pairs(raw) do
					if value and type(key) == 'string' then
						values[#values + 1] = key
					end
				end
			end

			if #values > 0 then
				return { __type = 'Dropdown', value = values }
			end
		end
	elseif kind == 'Input' then
		if type(raw) == 'string' or type(raw) == 'number' or type(raw) == 'boolean' then
			return { __type = 'Input', value = tostring(raw) }
		end
	elseif kind == 'Colorpicker' and type(raw) == 'table' then
		local color = raw.Color or raw.HexValue or raw.value
		local transparency = tonumber(raw.Transparency)

		if transparency == nil and tonumber(raw.Alpha) then
			transparency = 1 - tonumber(raw.Alpha)
		end

		if typeof(color) == 'Color3' then
			color = color:ToHex()
		elseif type(color) == 'string' then
			color = color:match('%x%x%x%x%x%x') or color
		end

		if type(color) == 'string' then
			return {
				__type = 'Colorpicker',
				value = color,
				transparency = transparency or 0,
			}
		end
	elseif kind == 'TargetKeybind' then
		if type(raw) == 'table' and raw.Key ~= nil then
			local key = tostring(raw.Key)

			key = key:match('([^%.]+)$') or key

			if key == 'MouseButton1' then
				key = 'MB1'
			elseif key == 'MouseButton2' then
				key = 'MB2'
			elseif key == 'MouseButton3' then
				key = 'MB3'
			end

			return {
				__type = 'TargetKeybind',
				value = key,
				mode = raw.Mode or 'Toggle',
			}
		end
	end

	return nil
end

local function WXHUB_CleanName(name)
	return (tostring(name or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function WXHUB_ConfigList()
	local names = {}
	local seen = {}

	local ok, list = pcall(function()
		return ObsidianUI.ConfigManager:AllConfigs()
	end)

	if ok and type(list) == 'table' then
		for _, name in ipairs(list) do
			if type(name) == 'string' and name ~= '' and not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
		end
	end

	for _, name in ipairs(WXHUB_LegacyConfigNames()) do
		if not seen[name] then
			seen[name] = true
			names[#names + 1] = name
		end
	end

	if WXHUB_CurrentConfig and WXHUB_CurrentConfig.Name and not seen[WXHUB_CurrentConfig.Name] then
		names[#names + 1] = WXHUB_CurrentConfig.Name
	end

	if #names == 0 then
		names[1] = 'WX HUB'
	end

	table.sort(names)

	return names
end

WXHUB_SaveConfig = function(name)
	name = WXHUB_CleanName(name)

	if name == '' then
		return false
	end

	local config = ObsidianUI.ConfigManager:CreateConfig(name)

	if not config then
		return false
	end

	local ok, result = pcall(function()
		return config:Save()
	end)

	if not ok or not result then
		return false
	end

	WXHUB_CurrentConfig = config
	pcall(function()
		config:SetAsCurrent()
	end)

	return true
end

WXHUB_LoadConfig = function(name)
	name = WXHUB_CleanName(name)

	if name == '' then
		return false
	end

	local path = WXHUB_Folder .. '/config/' .. name .. '.json'
	local isNewConfig = isfile and isfile(path)

	if not isNewConfig then
		local legacyPath = WXHUB_LegacyConfigPath(name)

		if not (isfile and isfile(legacyPath)) then
			return false
		end

		local readOk, legacyRaw = pcall(function()
			return readfile(legacyPath)
		end)

		if not (readOk and type(legacyRaw) == 'string' and legacyRaw ~= '') then
			return false
		end

		local decodeOk, legacy = pcall(function()
			return game:GetService('HttpService'):JSONDecode(legacyRaw)
		end)

		if not (decodeOk and type(legacy) == 'table') then
			return false
		end

		local legacyConfig = WXHUB_CurrentConfig or ObsidianUI.ConfigManager:CreateConfig('WX HUB')
		local legacyElements = legacyConfig.Elements or {}

		for flag, raw in pairs(legacy) do
			if type(flag) == 'string' and not flag:match('^__') then
				local element = legacyElements[flag]

				if element then
					local entry = WXHUB_LegacyEntry(element, raw)

					if entry then
						local parser = ObsidianUI.ConfigManager.Parser[entry.__type]

						if parser and type(parser.Load) == 'function' then
							pcall(parser.Load, element, entry)
						end
					end
				end
			end
		end

		local imported = ObsidianUI.ConfigManager:CreateConfig(name)

		if imported then
			WXHUB_CurrentConfig = imported
			pcall(function() imported:SetAsCurrent() end)
		end

		if type(Library._OnConfigLoaded) == 'function' then
			pcall(Library._OnConfigLoaded, name)
		end

		return true
	end

	local parsed, raw = pcall(function()
		return readfile(path)
	end)

	if not (parsed and type(raw) == 'string' and raw ~= '') then
		return false
	end

	local decodedOk, decoded = pcall(function()
		return game:GetService('HttpService'):JSONDecode(raw)
	end)

	if not (decodedOk and type(decoded) == 'table') then
		return false
	end

	local config = ObsidianUI.ConfigManager:CreateConfig(name)

	if not config then
		return false
	end

	local elements = config.Elements
	local parser = ObsidianUI.ConfigManager.Parser
	local saved = decoded.__elements or decoded

	for flag, data in pairs(saved) do
		local element = elements[flag]

		if element and type(data) == 'table' and type(data.__type) == 'string' then
			local p = parser[data.__type]

			if p and type(p.Load) == 'function' then
				pcall(function()
					p.Load(element, data)
				end)
			end
		end
	end

	WXHUB_CurrentConfig = config
	pcall(function()
		config:SetAsCurrent()
	end)

	if type(Library._OnConfigLoaded) == 'function' then
		pcall(Library._OnConfigLoaded, name)
	end

	return true
end

function Library:ListConfigs()
	return WXHUB_ConfigList()
end

function Library:SaveConfig(name)
	return WXHUB_SaveConfig(name)
end

function Library:LoadConfig(name)
	return WXHUB_LoadConfig(name)
end

function Library:DeleteConfig(name)
	name = WXHUB_CleanName(name)

	if name == '' then
		return false
	end

	local config = ObsidianUI.ConfigManager:GetConfig(name) or ObsidianUI.ConfigManager:CreateConfig(name)

	if not config then
		return false
	end

	local ok = pcall(function()
		config:Delete()
	end)

	local legacyPath = WXHUB_LegacyConfigPath(name)

	if isfile and isfile(legacyPath) then
		pcall(delfile, legacyPath)
	end

	if (name == 'WX HUB' or WXHUB_CurrentConfig == config) and WXHUB_CurrentConfig then
		WXHUB_CurrentConfig = ObsidianUI.ConfigManager:CreateConfig('WX HUB')
	end

	return ok
end

function Library:GetAutoload()
	local ok, name = pcall(function()
		if isfile and isfile(WXHUB_AutoloadPath) then
			return readfile(WXHUB_AutoloadPath)
		end

		local legacyPath = (Library.Directory .. '/autoload.txt')

		if isfile and isfile(legacyPath) then
			return readfile(legacyPath)
		end
	end)

	if ok and type(name) == 'string' and name ~= '' then
		return name
	end

	return nil
end

function Library:SetAutoload(name)
	name = WXHUB_CleanName(name)

	if name == '' then
		return false
	end

	WXHUB_EnsureFolder(WXHUB_Folder)

	local ok = pcall(writefile, WXHUB_AutoloadPath, name)

	return ok and name or false
end

function Library:ClearAutoload()
	local ok = true

	if isfile and isfile(WXHUB_AutoloadPath) then
		ok = pcall(delfile, WXHUB_AutoloadPath)
	end

	local legacyPath = (Library.Directory .. '/autoload.txt')

	if isfile and isfile(legacyPath) then
		pcall(delfile, legacyPath)
	end

	return ok
end

function Library:LoadAutoload()
	local name = self:GetAutoload()

	if not name then
		return nil
	end

	if self:LoadConfig(name) then
		return name
	end

	return nil
end

--==================================================================
-- 主题列表
--==================================================================
local function WXHUB_GetThemeNames()
	local names = {}
	local ok, themes = pcall(function()
		return ObsidianUI.Window:GetThemes()
	end)

	if ok and type(themes) == 'table' then
		for name in pairs(themes) do
			if type(name) == 'string' then
				names[#names + 1] = name
			end
		end
	end

	table.sort(names)

	if #names == 0 then
		names[1] = '默认'
	end

	return names
end

local function WXHUB_ThemeLabels(names)
	local labels = {}

	for _, name in ipairs(names) do
		labels[name] = WXHUB_Themes[name] or name
	end

	return labels
end

--==================================================================
-- 水印
--==================================================================
local function WXHUB_CreateWatermark(name)
	local root = Library:Create('Frame', {
		Name = 'WXHUB_Watermark',
		Parent = WXHUB_LegacyGui,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		BackgroundColor3 = Library.Theme.Background,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Visible = true,
		ZIndex = 30,
	}):AddToTheme({
		BackgroundColor3 = 'Background',
	})

	local highlight = Library:Create('Frame', {
		Name = 'Highlight',
		Parent = root.Instance,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Library.Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 31,
	}):AddToTheme({
		BackgroundColor3 = 'Accent',
	})

	local padding = Instance.new('UIPadding')
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = root.Instance

	local corner = Instance.new('UICorner')
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = root.Instance

	local label = Library:Create('TextLabel', {
		Name = 'Text',
		Parent = root.Instance,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		FontFace = Library.Font,
		TextSize = 14,
		RichText = true,
		TextColor3 = Library.Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Text = '',
		ZIndex = 31,
	}):AddToTheme({
		TextColor3 = 'Text',
	})

	label.Instance.FontFace = Library.Font

	-- 拖拽水印。
	do
		local dragging, dragInput, dragStart, startPos = false, nil, nil, nil

		root.Instance.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end

			dragging = true
			dragInput = input
			dragStart = input.Position
			startPos = root.Instance.Position
		end)

		Library:Connect(game:GetService('UserInputService').InputChanged, function(input)
			if not dragging or input ~= dragInput then
				return
			end

			local delta = input.Position - dragStart

			root.Instance.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end)

		Library:Connect(game:GetService('UserInputService').InputEnded, function()
			dragging = false
			dragInput = nil
		end)
	end

	local fields = {
		Fps = true,
		Ping = true,
		Time = true,
	}

	local gameName
	local executorName
	local fps, frameCount, lastSecond = 0, 0, os.clock()

	pcall(function()
		executorName = identifyexecutor and identifyexecutor() or nil
	end)

	if not executorName then
		pcall(function()
			executorName = getexecutorname and getexecutorname() or nil
		end)
	end

	if not executorName then
		executorName = '未知'
	end

	task.spawn(function()
		pcall(function()
			gameName = game:GetService('MarketplaceService'):GetProductInfo(game.PlaceId).Name
		end)

		if not gameName or gameName == '' then
			gameName = 'Rivals'
		end
	end)

	local function escape(value)
		value = tostring(value or '')

		value = value:gsub('&', '&amp;')
		value = value:gsub('<', '&lt;')
		value = value:gsub('>', '&gt;')

		return value
	end

	local function render()
		local accent = Library.Theme.Accent:ToHex()
		local text = Library.Theme.Text:ToHex()
		local muted = Library.Theme['Inactive Text']:ToHex()
		local parts = { '<font color="#' .. accent .. '"><b>' .. escape(name or 'WX HUB') .. '</b></font>' }

		local function add(labelText, value)
			parts[#parts + 1] = '<font color="#' .. muted .. '">  ' .. labelText .. ' </font><font color="#' .. text .. '"><b>' .. escape(value) .. '</b></font>'
		end

		if fields.Fps then
			add('FPS', tostring(math.floor(fps + 0.5)))
		end

		if fields.Ping then
			local ping = 0

			pcall(function()
				ping = game:GetService('Stats').Network.ServerStatsItem['Data Ping']:GetValue()
			end)

			add('延迟', tostring(math.floor(tonumber(ping) or 0)) .. 'ms')
		end

		if fields.Time then
			add('时间', os.date('%H:%M:%S'))
		end

		if fields.Game then
			add('游戏', gameName or 'Rivals')
		end

		if fields.Executor then
			add('执行器', executorName)
		end

		local result = table.concat(parts)

		if label.Instance.Text ~= result then
			label.Instance.Text = result
		end
	end

	Library:Connect(game:GetService('RunService').RenderStepped, function()
		frameCount = frameCount + 1

		local now = os.clock()

		if now - lastSecond >= 1 then
			fps = frameCount / (now - lastSecond)
			frameCount = 0
			lastSecond = now

			render()
		end
	end)

	task.spawn(function()
		while not Library.Unloaded do
			task.wait(0.35)

			if root.Instance and root.Instance.Parent then
				render()
			end
		end
	end)

	render()

	local object = {
		Frame = root.Instance,
		Visible = true,
		Fields = fields,
	}

	function object:Toggle(state)
		self.Visible = state == true
		root.Instance.Visible = self.Visible
	end

	function object:SetFields(list)
		local map = {}

		if type(list) == 'table' then
			for _, key in ipairs(list) do
				map[key] = true
			end
		end

		fields = map
		self.Fields = map
		render()
	end

	function object:SetText(text)
		name = tostring(text or 'WX HUB')
		render()
	end

	function object:SetVisibility(state)
		self:Toggle(state)
	end

	return object
end

--==================================================================
-- 按键列表（悬浮面板）
--==================================================================
local function WXHUB_CreateKeybindList()
	local root = Library:Create('Frame', {
		Name = 'WXHUB_KeybindList',
		Parent = WXHUB_LegacyGui,
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0, 16, 0, 16),
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Library.Theme.Background,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Visible = true,
		ZIndex = 30,
	}):AddToTheme({
		BackgroundColor3 = 'Background',
	})

	local corner = Instance.new('UICorner')
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = root.Instance

	local padding = Instance.new('UIPadding')
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 10)
	padding.Parent = root.Instance

	local layout = Instance.new('UIListLayout')
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root.Instance

	local title = Library:Create('TextLabel', {
		Name = 'Title',
		Parent = root.Instance,
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = '按键列表',
		TextSize = 14,
		TextColor3 = Library.Theme.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Library.BoldFont,
		ZIndex = 32,
	}):AddToTheme({
		TextColor3 = 'Accent',
	})

	local rows = {}

	for index, entry in ipairs(WXHUB_KeybindEntries) do
		local row = Library:Create('Frame', {
			Name = 'Row' .. tostring(index),
			Parent = root.Instance,
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			ZIndex = 31,
		})

		local nameLabel = Library:Create('TextLabel', {
			Name = 'Name',
			Parent = row.Instance,
			Size = UDim2.new(1, -82, 1, 0),
			BackgroundTransparency = 1,
			Text = entry.title,
			TextSize = 12,
			TextColor3 = Library.Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			FontFace = Library.Font,
			ZIndex = 32,
		}):AddToTheme({
			TextColor3 = 'Text',
		})

		local keyLabel = Library:Create('TextLabel', {
			Name = 'Key',
			Parent = row.Instance,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 0),
			Size = UDim2.fromOffset(80, 16),
			BackgroundTransparency = 1,
			Text = '未绑定',
			TextSize = 12,
			TextColor3 = Library.Theme['Inactive Text'],
			TextXAlignment = Enum.TextXAlignment.Right,
			FontFace = Library.Font,
			ZIndex = 32,
		}):AddToTheme({
			TextColor3 = 'Inactive Text',
		})

		rows[#rows + 1] = {
			entry = entry,
			name = nameLabel,
			key = keyLabel,
		}
	end

	if #rows == 0 then
		local empty = Library:Create('TextLabel', {
			Name = 'Empty',
			Parent = root.Instance,
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Text = '暂无按键绑定',
			TextSize = 12,
			TextColor3 = Library.Theme['Inactive Text'],
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Library.Font,
		}):AddToTheme({
			TextColor3 = 'Inactive Text',
		})
	end

	local function update()
		for _, row in ipairs(rows) do
			local key = tostring(row.entry.element.Value or '')
			local mode = row.entry.mode or row.entry.element.Mode or 'Toggle'

			if type(row.entry.element.SyncMode) == 'function' then
				row.entry.element:SyncMode()
				mode = row.entry.element.Mode or mode
			end

			local keyText = (key == '' or key == 'None') and '未绑定' or key
			keyText = keyText .. ' · ' .. WXHUB_KeyModeLabel(mode)

			if row.key.Instance.Text ~= keyText then
				row.key.Instance.Text = keyText
			end

			local active = false

			if row.entry.element then
				active = row.entry.element.Toggled == true
			elseif row.entry.parentToggle then
				active = row.entry.parentToggle.Value == true
			end

			if row.name then
				row.name.Instance.Text = row.entry.title
			end

			row.key.Instance.TextColor3 = active and Library.Theme.Accent or Library.Theme['Inactive Text']
		end
	end

	task.spawn(function()
		while not Library.Unloaded do
			task.wait(0.35)

			if root.Instance and root.Instance.Parent then
				update()
			end
		end
	end)

	update()

	local object = {
		Frame = root.Instance,
		Visible = true,
	}

	function object:Toggle(state)
		self.Visible = state == true
		root.Instance.Visible = self.Visible
	end

	function object:SetVisibility(state)
		self:Toggle(state)
	end

	return object
end

Library._BuildWatermark = WXHUB_CreateWatermark
Library._BuildKeybindList = WXHUB_CreateKeybindList

--==================================================================
-- 设置页（YZ 控件）
--==================================================================
local function WXHUB_BuildSettingsUI(settingsTab)
	if Library._SettingsBuilt then
		return
	end

	Library._SettingsBuilt = true

	local watermark = WXHUB_CreateWatermark('WX HUB')
	local keybindList = WXHUB_CreateKeybindList()
	Library._Watermark = watermark
	Library._KeybindList = keybindList

	local menuSection = settingsTab:Section({
		Side = 'Left',
		Name = '菜单',
	})

	menuSection:Keybind({
		Name = '菜单按键',
		Flag = 'menu_key',
		Default = Library.MenuKey,
		Mode = 'Toggle',
		NoList = true,
		Changed = function(key)
			local keyCode = Enum.KeyCode[key]

			if keyCode then
				Library.MenuKey = keyCode
				Library.MenuKeybind = key
				ObsidianUI.Library.ToggleKeybind = keyCode
			end
		end,
	})

	menuSection:Toggle({
		Name = '水印',
		Flag = 'menu_watermark',
		Default = true,
		Callback = function(state)
			watermark:Toggle(state)
		end,
	})

	menuSection:Dropdown({
		Name = '水印字段',
		Flag = 'menu_watermark_fields',
		Items = { 'Fps', 'Ping', 'Time', 'Game', 'Executor' },
		Multi = true,
		Default = { 'Fps', 'Ping', 'Time' },
		Callback = function(state)
			watermark:SetFields(state)
		end,
	})

	menuSection:Toggle({
		Name = '按键列表',
		Flag = 'menu_keybind_list',
		Default = true,
		Callback = function(state)
			keybindList:Toggle(state)
		end,
	})

	menuSection:Button({
		Name = '重新加入',
		Callback = function()
			local teleport = cloneref and cloneref(game:GetService('TeleportService')) or game:GetService('TeleportService')

			pcall(function()
				teleport:Teleport(game.PlaceId, game:GetService('Players').LocalPlayer)
			end)
		end,
		Sub = {
			Name = '卸载',
			Callback = function()
				Library:Unload()
			end,
		},
	})

	local appearanceSection = settingsTab:Section({
		Side = 'Right',
		Name = '外观',
	})

	local themes = WXHUB_GetThemeNames()
	local currentTheme = '默认'

	pcall(function()
		currentTheme = ObsidianUI.Window:GetCurrentTheme()
	end)

	local themeElement = appearanceSection:Dropdown({
		Name = '主题',
		Flag = 'theme',
		Items = themes,
		Labels = WXHUB_ThemeLabels(themes),
		Default = currentTheme,
		Callback = function(value)
			if type(value) == 'table' then
				value = value[1]
			end

			if type(value) == 'string' and value ~= '' then
				pcall(function()
					ObsidianUI.Window:SetTheme(value)
				end)
			end
		end,
	})

	local configSection = settingsTab:Section({
		Side = 'Left',
		Name = '配置',
	})

	local configNames = WXHUB_ConfigList()
	local selectedConfig = WXHUB_CurrentConfig and WXHUB_CurrentConfig.Name or 'WX HUB'

	local configNameInput
	local configList

	configNameInput = configSection:Input({
		Name = '配置名称',
		Placeholder = '例如：我的配置',
		Default = selectedConfig,
		Callback = function() end,
	})

	configList = configSection:Dropdown({
		Name = '配置列表',
		Items = configNames,
		Default = selectedConfig,
		Callback = function(value)
			if type(value) == 'table' then
				value = value[1]
			end

			if type(value) == 'string' and value ~= '' then
				selectedConfig = value

				if configNameInput then
					pcall(function()
						configNameInput:Set(value)
					end)
				end
			end
		end,
	})

	local autoloadLabel
	local function refreshConfigs(name)
		configNames = WXHUB_ConfigList()
		name = WXHUB_CleanName(name or selectedConfig or 'WX HUB')

		if configList then
			pcall(function()
				configList:Refresh(configNames)
				configList:Set(name)
			end)
		end

		selectedConfig = name

		if configNameInput then
			pcall(function()
				configNameInput:Set(name)
			end)
		end
	end

	Library._OnConfigLoaded = function(name)
		selectedConfig = name or selectedConfig
		refreshConfigs(selectedConfig)
	end

	local function notify(message)
		Library:Notify(message, 3)
	end

	configSection:Button({
		Name = '保存配置',
		Callback = function()
			if not configNameInput then
				return
			end

			local name = WXHUB_CleanName(configNameInput.Value)

			if name == '' then
				notify('请先输入配置名称')

				return
			end

			if WXHUB_SaveConfig(name) then
				selectedConfig = name
				refreshConfigs(name)
				notify('已保存配置：' .. name)
			else
				notify('保存失败')
			end
		end,
	})

	configSection:Button({
		Name = '加载配置',
		Callback = function()
			local name = WXHUB_CleanName(selectedConfig)

			if name == '' then
				notify('请先选择一个配置')

				return
			end

			if WXHUB_LoadConfig(name) then
				selectedConfig = name
				refreshConfigs(name)
				notify('已加载配置：' .. name)
			else
				notify('加载失败：' .. name)
			end
		end,
	})

	configSection:Button({
		Name = '删除配置',
		Callback = function()
			local name = WXHUB_CleanName(selectedConfig)

			if name == '' then
				notify('请先选择一个配置')

				return
			end

			if Library:DeleteConfig(name) then
				selectedConfig = 'WX HUB'
				refreshConfigs(selectedConfig)
				notify('已删除配置：' .. name)
			else
				notify('删除失败：' .. name)
			end
		end,
	})

	configSection:Button({
		Name = '刷新列表',
		Callback = function()
			refreshConfigs(selectedConfig)
			notify('已刷新配置列表')
		end,
	})

	autoloadLabel = configSection:Label('自动加载：' .. (Library:GetAutoload() or '无'))

	local function refreshAutoload()
		local name = Library:GetAutoload() or '无'

		if autoloadLabel and autoloadLabel.SetText then
			autoloadLabel:SetText('自动加载：' .. name)
		end
	end

	configSection:Button({
		Name = '设为自动加载',
		Callback = function()
			local name = WXHUB_CleanName(selectedConfig)

			if name == '' then
				notify('请先选择一个配置')

				return
			end

			if Library:SetAutoload(name) then
				refreshAutoload()
				notify('已设为自动加载：' .. name)
			else
				notify('设置自动加载失败')
			end
		end,
		Sub = {
			Name = '取消自动加载',
			Callback = function()
				Library:ClearAutoload()
				refreshAutoload()
				notify('已取消自动加载')
			end,
		},
	})

	if themeElement then
		pcall(function()
			themeElement:Set(currentTheme)
		end)
	end

	if configList then
		pcall(function()
			configList:Set(selectedConfig)
		end)
	end
end



--==================================================================
-- “功能列表”页：列出 WX HUB 的按键功能，可直接改键 / 开关
--==================================================================
WXHUB_BuildFeatureList = function()
	local yzTab = WXHUB_YZTabs.binds

	if not yzTab or yzTab._featureListBuilt then
		return
	end

	yzTab._featureListBuilt = true

	local page = yzTab:GetGridPage()

	if not page then
		return
	end

	local list = Instance.new('UIListLayout')
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = page

	local hint = Library:Create('TextLabel', {
		Name = 'Hint',
		Parent = page,
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		Text = '点击「按键」后按下新按键改键；点击「模式」切换开关 / 按住 / 始终；点击「状态」开关对应功能。',
		TextSize = 12,
		TextColor3 = Library.Theme['Inactive Text'],
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Library.Font,
	}):AddToTheme({
		TextColor3 = 'Inactive Text',
	})

	local header = Library:Create('Frame', {
		Name = 'Header',
		Parent = page,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
	})

	local function headerLabel(text, position, size, anchor)
		return Library:Create('TextLabel', {
			Parent = header.Instance,
			AnchorPoint = anchor or Vector2.new(0, 0),
			Position = position,
			Size = size,
			BackgroundTransparency = 1,
			Text = text,
			TextSize = 12,
			TextColor3 = Library.Theme['Inactive Text'],
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Library.Font,
		}):AddToTheme({
			TextColor3 = 'Inactive Text',
		})
	end

	headerLabel('功能', UDim2.fromOffset(12, 0), UDim2.new(1, -250, 1, 0))
	headerLabel('按键', UDim2.new(1, -190, 0, 0), UDim2.fromOffset(90, 22), Vector2.new(1, 0))
	headerLabel('模式', UDim2.new(1, -80, 0, 0), UDim2.fromOffset(56, 22), Vector2.new(1, 0))
	headerLabel('状态', UDim2.new(1, -8, 0, 0), UDim2.fromOffset(48, 22), Vector2.new(1, 0))

	local rows = {}
	local capturing = nil
	local captureConnection = nil

	local function stopCapture()
		capturing = nil

		if captureConnection then
			captureConnection:Disconnect()
			captureConnection = nil
		end

		if hint.Instance then
			hint.Instance.Text = '点击「按键」后按下新按键改键；点击「模式」切换开关 / 按住 / 始终；点击「状态」开关对应功能。'
		end
	end

	local function update()
		for _, row in ipairs(rows) do
			local entry = row.entry
			local key = tostring(entry.element.Value or '')
			local label = (key == '' or key == 'None') and '未绑定' or key

			row.key.Instance.Text = label
			row.key.Instance.TextColor3 = (label == '未绑定') and Library.Theme['Inactive Text'] or Library.Theme.Text
			row.key.Instance.BackgroundColor3 = (label == '未绑定') and Library.Theme.Content or Library.Theme.Accent
			row.key.Instance.BackgroundTransparency = (label == '未绑定') and 0.4 or 0.2

			if type(entry.element.SyncMode) == 'function' then
				entry.element:SyncMode()
			end

			local mode = entry.element.Mode or entry.mode or 'Toggle'
			row.mode.Instance.Text = WXHUB_KeyModeLabel(mode)
			row.mode.Instance.TextColor3 = Library.Theme.Text

			local active = false

			if entry.parentToggle then
				active = entry.parentToggle.Value == true
			elseif entry.element.Object then
				active = entry.element.Object.Toggled == true
			end

			row.state.Instance.Text = active and '开启' or '关闭'
			row.state.Instance.TextColor3 = active and Color3.fromRGB(105, 220, 150) or Color3.fromRGB(255, 105, 125)
			row.state.Instance.BackgroundColor3 = active and Color3.fromRGB(105, 220, 150) or Library.Theme.Content
			row.state.Instance.BackgroundTransparency = active and 0.82 or 0.4
		end
	end

	local function makeButton(parent, width, right, fill)
		return Library:Create('TextButton', {
			Parent = parent.Instance,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -right, 0.5, 0),
			Size = UDim2.fromOffset(width, 26),
			BackgroundColor3 = fill,
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			FontFace = Library.Font,
			TextSize = 12,
			TextColor3 = Library.Theme.Text,
			Text = '',
		}):AddToTheme({
			BackgroundColor3 = 'Content',
			TextColor3 = 'Text',
		})
	end

	local function beginCapture(entry, button)
		if capturing then
			return
		end

		capturing = entry
		button.Instance.Text = '请按键...'
		hint.Instance.Text = '正在等待新的按键…按 Esc 取消，按 Backspace 清除绑定。'

		captureConnection = game:GetService('UserInputService').InputBegan:Connect(function(input)
			if not capturing then
				return
			end

			local key

			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Escape then
					stopCapture()
					update()
					return
				elseif input.KeyCode == Enum.KeyCode.Backspace then
					key = 'None'
				else
					key = input.KeyCode.Name
				end
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				key = 'MB1'
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				key = 'MB2'
			elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
				key = 'MB3'
			end

			if key then
				pcall(function()
					capturing.element:SetKey(key)
				end)

				stopCapture()
				update()
			end
		end)

		task.delay(6, function()
			if capturing == entry then
				stopCapture()
				update()
			end
		end)
	end

	for index, entry in ipairs(WXHUB_KeybindEntries) do
		local row = Library:Create('Frame', {
			Name = 'Feature' .. tostring(index),
			Parent = page,
			LayoutOrder = index + 1,
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = Library.Theme.Content,
			BackgroundTransparency = 0.72,
			BorderSizePixel = 0,
		}):AddToTheme({
			BackgroundColor3 = 'Content',
		})

		local corner = Instance.new('UICorner')
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = row.Instance

		local stroke = Instance.new('UIStroke')
		stroke.Color = Library.Theme['Outline 1']
		stroke.Transparency = 0.85
		stroke.Thickness = 1
		stroke.Parent = row.Instance

		local nameLabel = Library:Create('TextLabel', {
			Parent = row.Instance,
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -250, 1, 0),
			BackgroundTransparency = 1,
			Text = entry.title,
			TextSize = 13,
			TextColor3 = Library.Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			FontFace = Library.Font,
		}):AddToTheme({
			TextColor3 = 'Text',
		})

		local keyButton = makeButton(row, 90, 190, Library.Theme.Content)
		local modeButton = makeButton(row, 56, 80, Library.Theme.Content)
		local stateButton = makeButton(row, 48, 8, Library.Theme.Content)

		local rowItems = {
			entry = entry,
			name = nameLabel,
			key = keyButton,
			mode = modeButton,
			state = stateButton,
		}

		rows[#rows + 1] = rowItems

		keyButton.Instance.MouseButton1Click:Connect(function()
			beginCapture(entry, keyButton)
		end)

		modeButton.Instance.MouseButton1Click:Connect(function()
			local current = entry.element.Mode or entry.mode or 'Toggle'

			if type(entry.element.SyncMode) == 'function' then
				entry.element:SyncMode()
				current = entry.element.Mode or current
			end

			local nextMode

			if current == 'Toggle' then
				nextMode = 'Hold'
			elseif current == 'Hold' then
				nextMode = 'Always'
			else
				nextMode = 'Toggle'
			end

			if type(entry.element.SetMode) == 'function' then
				entry.element:SetMode(nextMode)
			end

			update()
		end)

		stateButton.Instance.MouseButton1Click:Connect(function()
			if entry.parentToggle then
				entry.parentToggle:Set(not (entry.parentToggle.Value == true))
			end

			update()
		end)
	end

	if #rows == 0 then
		local empty = Library:Create('TextLabel', {
			Parent = page,
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundTransparency = 1,
			Text = '暂无按键功能',
			TextSize = 13,
			TextColor3 = Library.Theme['Inactive Text'],
			TextXAlignment = Enum.TextXAlignment.Left,
			FontFace = Library.Font,
		}):AddToTheme({
			TextColor3 = 'Inactive Text',
		})
	end

	update()

	task.spawn(function()
		while not Library.Unloaded do
			task.wait(0.35)

			if page.Parent and not capturing then
				update()
			end
		end
	end)
end


--==================================================================
-- 命中提示（WX HUB 的“提示位置”仍由原 Anchor 设置控制）
--==================================================================
local WXHUB_ToastFrame = nil
local WXHUB_ToastLabel = nil
local WXHUB_ToastVersion = 0

local function WXHUB_ToastPosition()
	local anchor = Library.ToastAnchor or 'Bottom'

	if anchor == 'Top' then
		return Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 70)
	elseif anchor == 'Center' then
		return Vector2.new(0.5, 0.5), UDim2.new(0.5, 0, 0.5, 0)
	end

	return Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -70)
end

local function WXHUB_EnsureToast()
	if WXHUB_ToastFrame and WXHUB_ToastFrame.Instance and WXHUB_ToastFrame.Instance.Parent then
		return
	end

	local root = Library:Create('Frame', {
		Name = 'WXHUB_Toast',
		Parent = WXHUB_LegacyGui,
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Library.Theme.Background,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		Active = false,
		ZIndex = 40,
	}):AddToTheme({
		BackgroundColor3 = 'Background',
	})

	local corner = Instance.new('UICorner')
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = root.Instance

	local stroke = Instance.new('UIStroke')
	stroke.Color = Library.Theme.Accent
	stroke.Thickness = 1
	stroke.Parent = root.Instance

	local padding = Instance.new('UIPadding')
	padding.PaddingTop = UDim.new(0, 9)
	padding.PaddingBottom = UDim.new(0, 9)
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.Parent = root.Instance

	local bar = Library:Create('Frame', {
		Name = 'Bar',
		Parent = root.Instance,
		Position = UDim2.new(0, 0, 0, 0),
		Size = UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = Library.Theme.Accent,
		BorderSizePixel = 0,
		ZIndex = 42,
	}):AddToTheme({
		BackgroundColor3 = 'Accent',
	})

	local label = Library:Create('TextLabel', {
		Name = 'Message',
		Parent = root.Instance,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = '',
		TextSize = 14,
		TextColor3 = Library.Theme.Text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		FontFace = Library.Font,
		ZIndex = 41,
	}):AddToTheme({
		TextColor3 = 'Text',
	})

	WXHUB_ToastFrame = root
	WXHUB_ToastLabel = label
end

function Library:SetToastAnchor(anchor)
	if anchor == 'Top' or anchor == 'Center' or anchor == 'Bottom' then
		self.ToastAnchor = anchor
	end

	if WXHUB_ToastFrame then
		local anchorPoint, position = WXHUB_ToastPosition()
		WXHUB_ToastFrame.Instance.AnchorPoint = anchorPoint
		WXHUB_ToastFrame.Instance.Position = position
	end
end

function Library:Toast(message, duration)
	-- 没有创建窗口时退回到普通通知，避免初始化阶段丢消息。
	if not (Library.Theme and Library.Theme.Background) or not WXHUB_LegacyGui or not WXHUB_LegacyGui.Parent then
		return self:Notify(message, duration)
	end

	WXHUB_EnsureToast()

	if not (WXHUB_ToastFrame and WXHUB_ToastLabel) then
		return self:Notify(message, duration)
	end

	WXHUB_ToastVersion = WXHUB_ToastVersion + 1
	local version = WXHUB_ToastVersion

	WXHUB_ToastLabel.Instance.Text = tostring(message or '')
	WXHUB_ToastFrame.Instance.Visible = true

	local anchorPoint, position = WXHUB_ToastPosition()
	WXHUB_ToastFrame.Instance.AnchorPoint = anchorPoint
	WXHUB_ToastFrame.Instance.Position = position

	task.delay(tonumber(duration) or 3, function()
		if version == WXHUB_ToastVersion and WXHUB_ToastFrame and WXHUB_ToastFrame.Instance.Parent then
			WXHUB_ToastFrame.Instance.Visible = false
		end
	end)

	return true
end


--==================================================================
-- 卡通外观面板（皮肤 / 挂件 / 挂饰 / 击杀特效）
--==================================================================
local function WXHUB_BuildCosmeticPanelImpl(tab, ItemLibrary, CosmeticLibrary, Changer)
	if not tab or tab._cosmeticBuilt then
		return
	end

	tab._cosmeticBuilt = true

	local yz = tab.YZ

	if not yz then
		return
	end

	local page = yz:GetGridPage()

	if not page then
		return
	end

	local WeaponItems = type(ItemLibrary) == 'table' and (ItemLibrary.Items or ItemLibrary) or {}
	local WeaponViewModels = type(ItemLibrary) == 'table' and ItemLibrary.ViewModels or {}
	local CosmeticItems = type(CosmeticLibrary) == 'table' and CosmeticLibrary.Cosmetics or {}
	local CategoryLabels = {
		Skin = '皮肤',
		Wrap = '挂件',
		Charm = '挂饰',
		Finisher = '击杀特效',
	}
	local CategoryOrder = { 'Skin', 'Wrap', 'Charm', 'Finisher' }
	local SelectedCategory = 'Skin'
	local SelectedWeapon
	local WeaponNames = {}
	local Weapons = {}
	local WeaponButtons = {}
	local WeaponRows = {}
	local CosmeticImages = {}
	local Cosmetics = {
		Skin = {},
		Wrap = {},
		Charm = {},
		Finisher = {},
	}
	local CardEntries = {}
	local RandomizeSelection = { 'Skin', 'Wrap', 'Charm', 'Finisher' }
	local RenderWeapons
	local RenderGrid

	local Constants = nil

	pcall(function()
		Constants = require(game:GetService('ReplicatedStorage').Modules.CONSTANTS)
	end)

	if type(Constants) == 'table' and type(Constants.COSMETIC_IMAGES) == 'table' then
		CosmeticImages = Constants.COSMETIC_IMAGES
	end

	local function GetImage(Data)
		if type(Data) ~= 'table' then
			return nil
		end

		return Data.ImageHighResolution or Data.Image or Data.Icon or Data.Thumbnail
	end

	local function GetKind(Data)
		if type(Data) ~= 'table' then
			return ''
		end

		local kind = Data.Type or Data.CosmeticType or Data.Slot

		return type(kind) == 'string' and string.lower(kind) or ''
	end

	local function GetCosmeticImage(name, data)
		return CosmeticImages[name] or GetImage(data)
	end

	local function AddWeapon(name, data)
		if type(name) ~= 'string' or name == '' or name == 'MISSING_WEAPON' then
			return
		end

		if Weapons[name] then
			Weapons[name].Image = Weapons[name].Image or GetImage(data)

			return
		end

		Weapons[name] = {
			Name = name,
			Image = GetImage(data),
		}

		WeaponNames[#WeaponNames + 1] = name
	end

	local function AddWeaponSource(source)
		if type(source) ~= 'table' then
			return
		end

		for key, data in pairs(source) do
			local name = type(data) == 'table' and data.Name or type(key) == 'string' and key or nil

			if name and not CosmeticItems[name] then
				AddWeapon(name, data)
			end
		end
	end

	local function AddOption(list, name, data, isCustom)
		if type(name) ~= 'string' or name == '' or name == 'MISSING_WRAP' then
			return
		end

		local kind = GetKind(data)

		if data and data.Hidden and kind ~= 'wrap' and kind ~= 'finisher' then
			return
		end

		local entry = {
			Id = name,
			Name = type(data) == 'table' and type(data.DisplayName) == 'string' and data.DisplayName or name,
			Image = GetCosmeticImage(name, data),
			Data = data,
			Custom = isCustom == true,
		}

		list[#list + 1] = entry
	end

	for name, data in pairs(CosmeticItems) do
		if type(name) == 'string' and type(data) == 'table' and name ~= 'none' and name ~= 'random' and name ~= 'MISSING_WRAP' then
			local kind = GetKind(data)

			if kind == 'skin' then
				if data.CustomSkin then
					continue
				end

				local weapon = data.ItemName or data.Item or data.Weapon

				if type(weapon) == 'string' and weapon ~= '' then
					Cosmetics.Skin[weapon] = Cosmetics.Skin[weapon] or {}
					AddOption(Cosmetics.Skin[weapon], name, data)
					AddWeapon(weapon, WeaponItems[weapon] or WeaponViewModels[weapon])
				end
			elseif kind == 'wrap' then
				if not data.CustomWrap then
					AddOption(Cosmetics.Wrap, name, data)
				end
			elseif kind == 'charm' then
				if not data.CustomCharm and not string.match(name, '^Season %d+') then
					AddOption(Cosmetics.Charm, name, data)
				end
			elseif kind == 'finisher' then
				AddOption(Cosmetics.Finisher, name, data)
			end
		end
	end

	AddWeaponSource(WeaponItems)
	AddWeaponSource(WeaponViewModels)

	table.sort(WeaponNames)

	for _, list in pairs(Cosmetics.Skin) do
		if type(list) == 'table' then
			table.sort(list, function(left, right)
				return tostring(left.Name) < tostring(right.Name)
			end)
		end
	end

	for _, category in ipairs({ 'Wrap', 'Charm', 'Finisher' }) do
		local list = Cosmetics[category]

		if type(list) == 'table' then
			table.sort(list, function(left, right)
				return tostring(left.Name) < tostring(right.Name)
			end)
		end
	end

	if Changer and type(Changer.Selections) == 'table' then
		for weapon in pairs(Changer.Selections.Skin or {}) do
			AddWeapon(weapon, WeaponItems[weapon] or WeaponViewModels[weapon])
		end
	end

	table.sort(WeaponNames)

	if #WeaponNames > 0 and not SelectedWeapon then
		SelectedWeapon = WeaponNames[1]
	end

	local function GetCustomEntries(category)
		if not Changer then
			return {}
		end

		local list = {}

		if category == 'Skin' then
			if type(Changer.GetCustomSkins) == 'function' then
				local ok, entries = pcall(Changer.GetCustomSkins, Changer, SelectedWeapon)

				if ok and type(entries) == 'table' then
					for _, entry in ipairs(entries) do
						if type(entry) == 'table' and entry.Id then
							list[#list + 1] = {
								Id = entry.Id,
								Name = entry.Name or entry.Id,
								Image = entry.Asset,
								Data = entry.Data,
								Custom = true,
							}
						end
					end
				end
			end
		else
			local method = category == 'Charm' and 'GetCustomCharms' or category == 'Wrap' and 'GetCustomWraps' or nil

			if method and type(Changer[method]) == 'function' then
				local ok, entries = pcall(Changer[method], Changer)

				if ok and type(entries) == 'table' then
					for _, entry in ipairs(entries) do
						if type(entry) == 'table' and entry.Id then
							list[#list + 1] = {
								Id = entry.Id,
								Name = entry.Name or entry.Id,
								Image = entry.Asset,
								Data = entry.Data,
								Custom = true,
							}
						end
					end
				end
			end
		end

		return list
	end

	local function GetOptions(category, search)
		local result = {}
		local base = category == 'Skin' and (Cosmetics.Skin[SelectedWeapon] or {}) or Cosmetics[category] or {}
		local custom = GetCustomEntries(category)
		local query = string.lower(tostring(search or ''))
		local seen = {}

		local function add(entry)
			if not entry or not entry.Id then
				return
			end

			if seen[entry.Id] then
				return
			end

			seen[entry.Id] = true

			if query ~= '' and not string.lower(tostring(entry.Name or entry.Id)):find(query, 1, true) then
				return
			end

			result[#result + 1] = entry
		end

		for _, entry in ipairs(base) do
			add(entry)
		end

		for _, entry in ipairs(custom) do
			add(entry)
		end

		table.sort(result, function(left, right)
			return tostring(left.Name) < tostring(right.Name)
		end)

		table.insert(result, 1, {
			Id = 'none',
			Name = '无',
			Image = nil,
			None = true,
		})

		return result
	end

	local function SelectionFor(category)
		if not Changer or type(Changer.Selections) ~= 'table' then
			return nil
		end

		if category == 'Skin' then
			return (Changer.Selections.Skin or {})[SelectedWeapon]
		end

		return (Changer.Selections[category] or {})[SelectedWeapon]
	end

	-- 注意：先做上面的数据，再根据实际面板尺寸构造。
	local root = Library:Create('Frame', {
		Name = 'CosmeticPage',
		Parent = page,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})

	local leftPanel = Library:Create('Frame', {
		Name = 'WeaponsPanel',
		Parent = root.Instance,
		Size = UDim2.new(0.32, -3, 1, 0),
		BackgroundTransparency = 1,
	})

	local rightPanel = Library:Create('Frame', {
		Name = 'CosmeticsPanel',
		Parent = root.Instance,
		Position = UDim2.new(0.32, 3, 0, 0),
		Size = UDim2.new(0.68, -3, 1, 0),
		BackgroundTransparency = 1,
	})

	local leftTitle = Library:Create('TextLabel', {
		Name = 'Title',
		Parent = leftPanel.Instance,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		Text = '武器',
		TextSize = 15,
		TextColor3 = Library.Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Library.BoldFont,
	}):AddToTheme({
		TextColor3 = 'Text',
	})

	local weaponCount = Library:Create('TextLabel', {
		Name = 'Count',
		Parent = leftPanel.Instance,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 3),
		Size = UDim2.fromOffset(70, 18),
		BackgroundTransparency = 1,
		Text = '0 把',
		TextSize = 12,
		TextColor3 = Library.Theme['Inactive Text'],
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = Library.Font,
	}):AddToTheme({
		TextColor3 = 'Inactive Text',
	})

	local weaponSearch = Library:Create('TextBox', {
		Name = 'WeaponSearch',
		Parent = leftPanel.Instance,
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundColor3 = Library.Theme.Content,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		FontFace = Library.Font,
		TextSize = 12,
		Text = '',
		PlaceholderText = '搜索武器',
		PlaceholderColor3 = Library.Theme['Inactive Text'],
		TextColor3 = Library.Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}):AddToTheme({
		BackgroundColor3 = 'Content',
		PlaceholderColor3 = 'Inactive Text',
		TextColor3 = 'Text',
	})

	local weaponSearchPad = Instance.new('UIPadding')
	weaponSearchPad.PaddingLeft = UDim.new(0, 7)
	weaponSearchPad.PaddingRight = UDim.new(0, 7)
	weaponSearchPad.Parent = weaponSearch.Instance

	local weaponSearchCorner = Instance.new('UICorner')
	weaponSearchCorner.CornerRadius = UDim.new(0, 5)
	weaponSearchCorner.Parent = weaponSearch.Instance

	local weaponSearchStroke = Instance.new('UIStroke')
	weaponSearchStroke.Color = Library.Theme['Outline 1']
	weaponSearchStroke.Thickness = 1
	weaponSearchStroke.Parent = weaponSearch.Instance

	local weaponList = Library:Create('ScrollingFrame', {
		Name = 'WeaponList',
		Parent = leftPanel.Instance,
		Position = UDim2.fromOffset(0, 57),
		Size = UDim2.new(1, 0, 1, -57),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 2,
		ScrollBarImageTransparency = 0.45,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ClipsDescendants = true,
	})

	local weaponListLayout = Instance.new('UIListLayout')
	weaponListLayout.Padding = UDim.new(0, 4)
	weaponListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	weaponListLayout.Parent = weaponList.Instance

	local rightTitle = Library:Create('TextLabel', {
		Name = 'Title',
		Parent = rightPanel.Instance,
		Size = UDim2.new(0, 180, 0, 24),
		BackgroundTransparency = 1,
		Text = '外观',
		TextSize = 15,
		TextColor3 = Library.Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Library.BoldFont,
	}):AddToTheme({
		TextColor3 = 'Text',
	})

	local itemCount = Library:Create('TextLabel', {
		Name = 'Count',
		Parent = rightPanel.Instance,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 3),
		Size = UDim2.fromOffset(90, 18),
		BackgroundTransparency = 1,
		Text = '0 项',
		TextSize = 12,
		TextColor3 = Library.Theme['Inactive Text'],
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = Library.Font,
	}):AddToTheme({
		TextColor3 = 'Inactive Text',
	})

	local categoryBar = Library:Create('Frame', {
		Name = 'Categories',
		Parent = rightPanel.Instance,
		Position = UDim2.fromOffset(0, 27),
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
	})

	local categoryButtons = {}

	for index, category in ipairs(CategoryOrder) do
		local button = Library:Create('TextButton', {
			Name = 'Category_' .. category,
			Parent = categoryBar.Instance,
			Position = UDim2.new((index - 1) / #CategoryOrder, 0, 0, 0),
			Size = UDim2.new(1 / #CategoryOrder, 0, 1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = CategoryLabels[category],
			TextSize = 13,
			TextColor3 = Library.Theme['Inactive Text'],
			FontFace = Library.Font,
		}):AddToTheme({
			TextColor3 = 'Inactive Text',
		})

		local underline = Library:Create('Frame', {
			Name = 'Underline',
			Parent = button.Instance,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 8, 1, -2),
			Size = UDim2.new(1, -16, 0, 2),
			BackgroundColor3 = Library.Theme.Accent,
			BorderSizePixel = 0,
			Visible = category == SelectedCategory,
		}):AddToTheme({
			BackgroundColor3 = 'Accent',
		})

		categoryButtons[category] = {
			Button = button,
			Underline = underline,
		}

		button.Instance.MouseButton1Click:Connect(function()
			if SelectedCategory == category then
				return
			end

			SelectedCategory = category
			RenderGrid()
		end)
	end

	local cosmeticSearch = Library:Create('TextBox', {
		Name = 'CosmeticSearch',
		Parent = rightPanel.Instance,
		Position = UDim2.fromOffset(0, 57),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundColor3 = Library.Theme.Content,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		FontFace = Library.Font,
		TextSize = 12,
		Text = '',
		PlaceholderText = '搜索外观',
		PlaceholderColor3 = Library.Theme['Inactive Text'],
		TextColor3 = Library.Theme.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}):AddToTheme({
		BackgroundColor3 = 'Content',
		PlaceholderColor3 = 'Inactive Text',
		TextColor3 = 'Text',
	})

	local cosmeticSearchPad = Instance.new('UIPadding')
	cosmeticSearchPad.PaddingLeft = UDim.new(0, 7)
	cosmeticSearchPad.PaddingRight = UDim.new(0, 7)
	cosmeticSearchPad.Parent = cosmeticSearch.Instance

	local cosmeticSearchCorner = Instance.new('UICorner')
	cosmeticSearchCorner.CornerRadius = UDim.new(0, 5)
	cosmeticSearchCorner.Parent = cosmeticSearch.Instance

	local cosmeticSearchStroke = Instance.new('UIStroke')
	cosmeticSearchStroke.Color = Library.Theme['Outline 1']
	cosmeticSearchStroke.Thickness = 1
	cosmeticSearchStroke.Parent = cosmeticSearch.Instance

	local cards = Library:Create('ScrollingFrame', {
		Name = 'Cards',
		Parent = rightPanel.Instance,
		Position = UDim2.fromOffset(0, 87),
		Size = UDim2.new(1, 0, 1, -87),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 2,
		ScrollBarImageTransparency = 0.45,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ClipsDescendants = true,
	})

	local cardsContent = Library:Create('Frame', {
		Name = 'CardsContent',
		Parent = cards.Instance,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})

	local cardsLayout = Instance.new('UIGridLayout')
	cardsLayout.CellPadding = UDim2.fromOffset(6, 6)
	cardsLayout.CellSize = UDim2.fromOffset(100, 86)
	cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardsLayout.Parent = cardsContent.Instance

	local emptyLabel = Library:Create('TextLabel', {
		Name = 'Empty',
		Parent = rightPanel.Instance,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -20, 0, 24),
		BackgroundTransparency = 1,
		Text = '没有匹配的外观',
		TextSize = 13,
		TextColor3 = Library.Theme['Inactive Text'],
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		FontFace = Library.Font,
	}):AddToTheme({
		TextColor3 = 'Inactive Text',
	})

	local function WeaponImage(name)
		local weapon = Weapons[name]

		if not weapon then
			return ''
		end

		if Changer and type(Changer.Selections) == 'table' then
			local selection = (Changer.Selections.Skin or {})[name]

			if type(selection) == 'string' and CosmeticItems[selection] then
				local skinImage = GetCosmeticImage(selection, CosmeticItems[selection])

				if type(skinImage) == 'string' and skinImage ~= '' then
					return skinImage
				end
			end
		end

		return type(weapon.Image) == 'string' and weapon.Image or ''
	end

	RenderWeapons = function()
		for _, row in ipairs(WeaponRows) do
			if row.Root then
				pcall(function()
					row.Root:Destroy()
				end)
			end
		end

		table.clear(WeaponRows)
		table.clear(WeaponButtons)

		local query = string.lower(tostring(weaponSearch.Instance.Text or ''))
		local shown = 0

		for _, name in ipairs(WeaponNames) do
			if query == '' or string.lower(name):find(query, 1, true) then
				shown = shown + 1
				local active = name == SelectedWeapon
				local button = Library:Create('TextButton', {
					Name = 'Weapon_' .. name,
					Parent = weaponList.Instance,
					LayoutOrder = shown,
					Size = UDim2.new(1, 0, 0, 28),
					BackgroundColor3 = active and Library.Theme.Content or Library.Theme.Background,
					BackgroundTransparency = active and 0.1 or 0.45,
					BorderSizePixel = 0,
					AutoButtonColor = false,
					Text = '',
				}):AddToTheme({
					BackgroundColor3 = 'Content',
				})

				local corner = Instance.new('UICorner')
				corner.CornerRadius = UDim.new(0, 5)
				corner.Parent = button.Instance

				local stroke = Instance.new('UIStroke')
				stroke.Color = active and Library.Theme.Accent or Library.Theme['Outline 3']
				stroke.Thickness = 1
				stroke.Parent = button.Instance

				local image = WeaponImage(name)

				if image ~= '' then
					local icon = Library:Create('ImageLabel', {
						Parent = button.Instance,
						Position = UDim2.fromOffset(4, 4),
						Size = UDim2.fromOffset(20, 20),
						BackgroundTransparency = 1,
						BorderSizePixel = 0,
						Image = image,
						ScaleType = Enum.ScaleType.Fit,
					})
				end

				local label = Library:Create('TextLabel', {
					Parent = button.Instance,
					Position = UDim2.fromOffset(image ~= '' and 29 or 8, 0),
					Size = UDim2.new(1, image ~= '' and -34 or -12, 1, 0),
					BackgroundTransparency = 1,
					Text = name,
					TextSize = 12,
					TextColor3 = active and Library.Theme.Text or Library.Theme['Inactive Text'],
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					FontFace = Library.Font,
				}):AddToTheme({
					TextColor3 = 'Text',
				})

				button.Instance.MouseButton1Click:Connect(function()
					SelectedWeapon = name

					RenderWeapons()
					RenderGrid()
				end)

				WeaponRows[#WeaponRows + 1] = {
					Root = button.Instance,
				}
				WeaponButtons[name] = button
			end
		end

		weaponCount.Instance.Text = tostring(shown) .. ' 把'

		local old = weaponList.Instance:FindFirstChild('EmptyWeapons')

		if old then
			old:Destroy()
		end

		if shown == 0 then
			local empty = Library:Create('TextLabel', {
				Name = 'EmptyWeapons',
				Parent = weaponList.Instance,
				Size = UDim2.new(1, 0, 0, 24),
				BackgroundTransparency = 1,
				Text = '没有匹配的武器',
				TextSize = 12,
				TextColor3 = Library.Theme['Inactive Text'],
				TextXAlignment = Enum.TextXAlignment.Center,
				FontFace = Library.Font,
			}):AddToTheme({
				TextColor3 = 'Inactive Text',
			})
		end
	end

	RenderGrid = function()
		for _, card in ipairs(CardEntries) do
			if card.Root then
				pcall(function()
					card.Root:Destroy()
				end)
			end
		end

		table.clear(CardEntries)

		for _, category in ipairs(CategoryOrder) do
			local item = categoryButtons[category]

			if item then
				item.Underline.Instance.Visible = category == SelectedCategory
				item.Button.Instance.TextColor3 = category == SelectedCategory and Library.Theme.Text or Library.Theme['Inactive Text']
			end
		end

		local options = GetOptions(SelectedCategory, cosmeticSearch.Instance.Text)
		local selection = SelectionFor(SelectedCategory)
		local count = #options - 1

		itemCount.Instance.Text = tostring(count) .. ' 项'

		for index, entry in ipairs(options) do
			local active

			if entry.None then
				active = selection == nil or selection == 'none'
			else
				active = selection == entry.Id
			end

			local card = Library:Create('TextButton', {
				Name = 'Card_' .. tostring(entry.Id),
				Parent = cardsContent.Instance,
				LayoutOrder = index,
				BackgroundColor3 = active and Library.Theme.Content or Library.Theme.Background,
				BackgroundTransparency = active and 0.05 or 0.45,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = '',
			}):AddToTheme({
				BackgroundColor3 = 'Content',
			})

			local corner = Instance.new('UICorner')
			corner.CornerRadius = UDim.new(0, 7)
			corner.Parent = card.Instance

			local stroke = Instance.new('UIStroke')
			stroke.Color = active and Library.Theme.Accent or Library.Theme['Outline 3']
			stroke.Thickness = active and 2 or 1
			stroke.Parent = card.Instance

			local image = entry.Image

			if not entry.None and type(image) == 'string' and image ~= '' then
				Library:Create('ImageLabel', {
					Parent = card.Instance,
					Position = UDim2.fromOffset(6, 5),
					Size = UDim2.new(1, -12, 0, 52),
					BackgroundTransparency = 1,
					BorderSizePixel = 0,
					Image = image,
					ScaleType = Enum.ScaleType.Fit,
				})
			else
				Library:Create('TextLabel', {
					Parent = card.Instance,
					Position = UDim2.fromOffset(6, 5),
					Size = UDim2.new(1, -12, 0, 52),
					BackgroundTransparency = 1,
					Text = entry.None and '∅' or '?',
					TextSize = entry.None and 26 or 22,
					TextColor3 = Library.Theme['Inactive Text'],
					TextXAlignment = Enum.TextXAlignment.Center,
					TextYAlignment = Enum.TextYAlignment.Center,
					FontFace = Library.BoldFont,
				}):AddToTheme({
					TextColor3 = 'Inactive Text',
				})
			end

			Library:Create('TextLabel', {
				Parent = card.Instance,
				Position = UDim2.fromOffset(6, 58),
				Size = UDim2.new(1, -12, 0, 24),
				BackgroundTransparency = 1,
				Text = entry.Name,
				TextSize = 11,
				TextColor3 = active and Library.Theme.Text or Library.Theme['Inactive Text'],
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				FontFace = Library.Font,
			}):AddToTheme({
				TextColor3 = 'Text',
			})

			card.Instance.MouseButton1Click:Connect(function()
				if not Changer then
					Library:Notify('外观模块尚未加载', 3)

					return
				end

				if not SelectedWeapon then
					Library:Notify('请先选择一把武器', 3)

					return
				end

				local ok, result = pcall(Changer.Apply, Changer, SelectedWeapon, SelectedCategory, entry.Id)

				if ok and result then
					RenderGrid()
				end
			end)

			CardEntries[#CardEntries + 1] = {
				Root = card.Instance,
			}
		end

		emptyLabel.Instance.Visible = #options <= 1
		emptyLabel.Instance.Text = SelectedWeapon and '没有匹配的外观' or '请选择武器'
	end

	weaponSearch.Instance:GetPropertyChangedSignal('Text'):Connect(function()
		RenderWeapons()
	end)

	cosmeticSearch.Instance:GetPropertyChangedSignal('Text'):Connect(function()
		RenderGrid()
	end)

	-- 设置页：随机 / 自定义资产。
	local SetupTab = setmetatable({
		Name = '皮肤设置',
		YZ = WXHUB_YZTabs.skin_setup,
		_destKey = 'skin_setup',
		_counts = { 0, 0 },
	}, {
		__index = WXHUB_TabMethods,
	})

	if SetupTab.YZ and not SetupTab.YZ._cosmeticSettingsBuilt then
		SetupTab.YZ._cosmeticSettingsBuilt = true

		local randomSection = SetupTab:Section({
			Side = 'Left',
			Name = '随机与重置',
		})

		randomSection:Toggle({
			Name = '反转挂件',
			Flag = 'cosmetic_invert_wrap',
			Default = Changer and Changer.InvertWrap == true or false,
			Callback = function(state)
				if Changer and type(Changer.SetWrapInverted) == 'function' then
					pcall(Changer.SetWrapInverted, Changer, state, SelectedWeapon)
				end
			end,
		})

		randomSection:Dropdown({
			Name = '随机类型',
			Flag = 'cosmetic_randomize_all_types',
			Items = table.clone(CategoryOrder),
			Labels = {
				Skin = '皮肤',
				Wrap = '挂件',
				Charm = '挂饰',
				Finisher = '击杀特效',
			},
			Multi = true,
			Default = table.clone(CategoryOrder),
			Callback = function(state)
				RandomizeSelection = type(state) == 'table' and table.clone(state) or {}
			end,
		})

		randomSection:Button({
			Name = '全部随机',
			Callback = function()
				if not Changer then
					return
				end

				local ok, result = pcall(Changer.RandomizeAll, Changer, table.clone(WeaponNames), table.clone(RandomizeSelection))

				if ok and result then
					if RenderGrid then
						RenderGrid()
					end
				end
			end,
			Sub = {
				Name = '重置全部',
				Callback = function()
					if Changer then
						pcall(Changer.Reset, Changer)

						if RenderGrid then
							RenderGrid()
						end
					end
				end,
			},
		})

		local customSection = SetupTab:Section({
			Side = 'Right',
			Name = '自定义资产',
		})

		local customSkinInput

		customSkinInput = customSection:Input({
			Name = '自定义皮肤资产 ID',
			Placeholder = '例如：123456789',
			Default = '',
		})

		customSection:Button({
			Name = '注册并应用皮肤',
			Callback = function()
				if not (Changer and SelectedWeapon and type(Changer.RegisterCustomSkin) == 'function') then
					return
				end

				local assetId = customSkinInput and tostring(customSkinInput.Value or '') or ''

				if assetId:match('%d+') == nil then
					Library:Notify('请输入有效的资产 ID', 3)

					return
				end

				local ok, entry = pcall(Changer.RegisterCustomSkin, Changer, SelectedWeapon, assetId)

				if ok and entry then
					pcall(Changer.Apply, Changer, SelectedWeapon, 'Skin', entry.Id)

					if RenderGrid then
						RenderGrid()
					end

					Library:Notify('已应用自定义皮肤', 3)
				else
					Library:Notify('注册自定义皮肤失败', 3)
				end
			end,
		})

		customSection:Button({
			Name = '重新加载自定义挂件',
			Callback = function()
				if Changer and type(Changer.ReloadCustomWraps) == 'function' then
					local ok, count = pcall(Changer.ReloadCustomWraps, Changer)

					if ok then
						if RenderGrid then
							RenderGrid()
						end

						Library:Notify('自定义挂件：' .. tostring(count or 0) .. ' 个', 3)
					else
						Library:Notify('读取自定义挂件失败', 3)
					end
				end
			end,
		})

		customSection:Button({
			Name = '重新加载自定义挂饰',
			Callback = function()
				if Changer and type(Changer.ReloadCustomCharms) == 'function' then
					local ok, count = pcall(Changer.ReloadCustomCharms, Changer)

					if ok then
						if RenderGrid then
							RenderGrid()
						end

						Library:Notify('自定义挂饰：' .. tostring(count or 0) .. ' 个', 3)
					else
						Library:Notify('读取自定义挂饰失败', 3)
					end
				end
			end,
		})
	end

	RenderWeapons()
	RenderGrid()

	if Changer then
		local oldChanged = Changer.OnChanged

		Changer.OnChanged = function(...)
			if type(oldChanged) == 'function' then
				pcall(oldChanged, ...)
			end

			if RenderGrid then
				RenderGrid()
			end
		end
	end

	ObsidianUI.AddThemeHook(function()
		if root.Instance and root.Instance.Parent then
			RenderWeapons()
			RenderGrid()
		end
	end)
end

-- UI 面板异常隔离：皮肤面板报错时不能中断后面所有 WX HUB 控件的创建。
WXHUB_BuildCosmeticPanel = function(...)
	local ok, err = pcall(WXHUB_BuildCosmeticPanelImpl, ...)

	if not ok then
		WXHUB_UIError('皮肤面板', err)
	end
end

getgenv().Library = Library

getgenv().WXHUB_BuildSettingsUI = function(...)
	local ok, err = pcall(WXHUB_BuildSettingsUI, ...)

	if not ok then
		WXHUB_UIError('设置页', err)
	end
end

getgenv().WXHUB_BuildFeatureList = function(...)
	local ok, err = pcall(WXHUB_BuildFeatureList, ...)

	if not ok then
		WXHUB_UIError('功能列表', err)
	end
end

end

local Library = getgenv().Library

-- Prevent the anti-tamper failure path from hard-locking the client.
function crash()
    return
end

local connect; connect = game:service('RunService').Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
    if not getfenv().isfunctionhooked then
        game:service'Players'.LocalPlayer:Kick("isfunctionhooked doesnt exist u jew")
        task.wait(0.60)
        setclipboard("no")
        connect:Disconnect()
        crash()
    end
    if isfunctionhooked(buffer.fromstring) then
        game:service'Players'.LocalPlayer:Kick("nice try")
        task.wait(0.60)
        setclipboard("no")
        connect:Disconnect()
        crash()
    elseif isfunctionhooked(game:service'SerializationService'.DeserializeInstancesAsync) then
        game:service'Players'.LocalPlayer:Kick("nice try")
        task.wait(0.60)
        setclipboard("no")
        connect:Disconnect()
        crash()
    end
end))

if not LPH_OBFUSCATED then
	LPH_ATTRIBUTES = function() end

	VM = function() end
end

local Config = getgenv().eteritum



    local Players = game:GetService("Players")
    local UserInputService = game:GetService("UserInputService")
    local RunService = game:GetService("RunService")
    local HttpService = game:GetService("HttpService")
    local TweenService = game:GetService("TweenService")
    local GuiService = game:GetService("GuiService")
    local CoreGui = cloneref(game:GetService("CoreGui"))
    local Lighting = cloneref(game:GetService('Lighting'))


local ReplicatedStorage = game:GetService"ReplicatedStorage"
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local FighterController = require(LocalPlayer.PlayerScripts.Controllers.FighterController)
local SubspaceTripmine = require(LocalPlayer.PlayerScripts.Modules.GameComponents.SubspaceTripmines)
local CameraController = require(LocalPlayer.PlayerScripts.Controllers.CameraController)
local Utility = require(ReplicatedStorage.Modules.Utility)
local MechanicsController = require(LocalPlayer.PlayerScripts.Controllers.MechanicsController)
local ControlsController = require(LocalPlayer.PlayerScripts.Controllers.ControlsController)
local ItemLibrary = require(ReplicatedStorage.Modules.ItemLibrary)
local EnumLibrary = require(ReplicatedStorage.Modules.EnumLibrary)
local CosmeticLibrary = require(ReplicatedStorage.Modules.CosmeticLibrary)
local Pages = require(LocalPlayer.PlayerScripts.Modules.UserInterface.Pages);
local RankProfile = require(ReplicatedStorage.Modules.SeasonLibrary).CurrentSeason.RankProfile
local RankIconModule = require(LocalPlayer.PlayerScripts.Modules.RankIcon)
local GameplayUtility = require(ReplicatedStorage.Modules.GameplayUtility)
local Gun = require(LocalPlayer.PlayerScripts.Modules.ItemTypes.Gun)
local flashbang = require(LocalPlayer.PlayerScripts.Modules.Items.Flashbang)
local AnimationLibrary = require(ReplicatedStorage.Modules.AnimationLibrary)
local Minigun = require(LocalPlayer.PlayerScripts.Modules.ViewModels.Minigun)
local PlayerData = require( LocalPlayer.PlayerScripts.Controllers.PlayerDataController );
local ClientItem = require( LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem );
local LightingController = require(LocalPlayer.PlayerScripts.Controllers.LightingController)
local ClientEntity = require( LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientEntity );
local ClientViewModel = require( LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel );
local ReplicatedClass = require( ReplicatedStorage.Modules.ReplicatedClass );

local elimination_slots = require(LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.FighterInterface.EliminationSlots)


local melee = require(LocalPlayer.PlayerScripts.Modules.ItemTypes.Melee)
local localfighter = FighterController.LocalFighter

local CosmeticChanger = { }; do
    local HookFunction, NewCClosure = hookfunction, newcclosure;
    local GetConnections = getconnections;
    local GetProtos = debug.getprotos or getprotos;
    local Categories = { Skin = true, Wrap = true, Charm = true, Finisher = true };
    local DataKey = ReplicatedClass : ToEnum( "Data" );
    local NameKey = ReplicatedClass : ToEnum( "Name" );
    local WrapKey = ReplicatedClass : ToEnum( "Wrap" );
    local CharmKey = ReplicatedClass : ToEnum( "Charm" );
    local Restores = { };
    local RespawnConnection;

    getgenv().cosmetic_changer = getgenv().cosmetic_changer or { };
    getgenv().cosmetic_changer.Selections = getgenv().cosmetic_changer.Selections or { };
    getgenv().cosmetic_changer.InvertWrap = getgenv().cosmetic_changer.InvertWrap == true;
    getgenv().cosmetic_changer.CustomSkinAssets = getgenv().cosmetic_changer.CustomSkinAssets or { };

    for Name in Categories do
        getgenv().cosmetic_changer.Selections[ Name ] = getgenv().cosmetic_changer.Selections[ Name ] or { };
    end

    CosmeticChanger.Selections = getgenv().cosmetic_changer.Selections;
    CosmeticChanger.Originals = { };
    CosmeticChanger.Refreshing = { };
    CosmeticChanger.Enabled = true;
    CosmeticChanger.InvertWrap = getgenv().cosmetic_changer.InvertWrap;
    CosmeticChanger.RandomChoices = { Skin = { }, Wrap = { }, Charm = { }, Finisher = { } };
    CosmeticChanger.CustomWraps = { };
    CosmeticChanger.CustomWrapById = { };
    CosmeticChanger.CustomCharms = { };
    CosmeticChanger.CustomCharmById = { };
    CosmeticChanger.CustomSkins = { };
    CosmeticChanger.CustomSkinById = { };

    local CustomWrapPrefix = "__ETERITUM_CUSTOM_WRAP__";
    local CustomCharmPrefix = "__ETERITUM_CUSTOM_CHARM__";
    local CustomSkinPrefix = "__ETERITUM_CUSTOM_SKIN__";
    local CustomWrapFolder = Library.Directory .. Library.Folders.CustomWraps;
    local CustomCharmFolder = Library.Directory .. Library.Folders.CustomCharms;
    local SupportedWrapExtensions = { png = true, jpg = true, jpeg = true, webp = true, bmp = true };
    local WrapTextures = LocalPlayer.PlayerScripts:WaitForChild( "Assets" ) : WaitForChild( "WrapTextures" );
    local CharmAssets = LocalPlayer.PlayerScripts:WaitForChild( "Assets" ) : WaitForChild( "Charms" );
    local CharmTemplate = CharmAssets:WaitForChild( "Golf Ball" );
    local ViewModelAssets = LocalPlayer.PlayerScripts:WaitForChild( "Assets" ) : WaitForChild( "ViewModels" );
    local ExistingCustomSkinFolder = ViewModelAssets : FindFirstChild( "Eteritum" );

    if ( ExistingCustomSkinFolder ) then
        ExistingCustomSkinFolder : Destroy( );
    end

    local CustomSkinModels = Instance.new( "Folder" );
    CustomSkinModels.Name = "Eteritum";
    CustomSkinModels.Parent = ViewModelAssets;
    local EmptyWrapPreviewId = "__ETERITUM_EMPTY_WRAP_PREVIEW__";
    local EmptyCharmPreviewId = "__ETERITUM_EMPTY_CHARM_PREVIEW__";
    local PreviousEmptyWrapPreview = CosmeticLibrary.Cosmetics[ EmptyWrapPreviewId ];
    local PreviousEmptyCharmPreview = CosmeticLibrary.Cosmetics[ EmptyCharmPreviewId ];

    local function NewWrapGroup( Color, TextureName )
        local Group = {
            Color = Color;
            Transparency = 0;
            Reflectance = 0;
            Material = Enum.Material.SmoothPlastic;
            MaterialVariant = "";
        };

        if ( TextureName ) then
            Group.Textures = TextureName;
        end

        return Group;
    end

    local EmptyWrapPreviewData = {
        Type = "Wrap";
        CustomWrap = true;
        Hidden = true;
        DisplayName = "";
        Image = "";
        ImageScale = 1;
        Rarity = "Legendary";
        WrapGroups = {
            [ 1 ] = NewWrapGroup( Color3.fromRGB( 82, 85, 89 ) );
            [ 2 ] = NewWrapGroup( Color3.fromRGB( 52, 55, 59 ) );
            [ 3 ] = NewWrapGroup( Color3.fromRGB( 31, 33, 36 ) );
        };
    };

    local function GetCustomImageAspect( Path )
        local Read, Data = pcall( readfile, Path );

        if ( not Read or type( Data ) ~= "string" ) then
            return 1;
        end

        local function U16BE( Index )
            local A, B = string.byte( Data, Index, Index + 1 );
            return A and B and A * 256 + B;
        end

        if ( string.sub( Data, 1, 8 ) == "\137PNG\13\10\26\10" ) then
            local A, B, C, D = string.byte( Data, 17, 20 );
            local E, F, G, H = string.byte( Data, 21, 24 );

            if ( A and H ) then
                local Width = ( ( A * 256 + B ) * 256 + C ) * 256 + D;
                local Height = ( ( E * 256 + F ) * 256 + G ) * 256 + H;
                return Height > 0 and math.clamp( Width / Height, 0.25, 4 ) or 1;
            end
        elseif ( string.byte( Data, 1 ) == 0xFF and string.byte( Data, 2 ) == 0xD8 ) then
            local Index = 3;

            while ( Index <= #Data - 8 ) do
                if ( string.byte( Data, Index ) ~= 0xFF ) then
                    Index += 1;
                    continue;
                end

                local Marker = string.byte( Data, Index + 1 );
                local Length = U16BE( Index + 2 );

                if ( not Marker or not Length or Length < 2 ) then
                    break;
                end

                if ( Marker >= 0xC0 and Marker <= 0xCF and Marker ~= 0xC4 and Marker ~= 0xC8 and Marker ~= 0xCC ) then
                    local Height = U16BE( Index + 5 );
                    local Width = U16BE( Index + 7 );
                    return Width and Height and Height > 0 and math.clamp( Width / Height, 0.25, 4 ) or 1;
                end

                Index += Length + 2;
            end
        elseif ( string.sub( Data, 1, 2 ) == "BM" ) then
            local A, B, C, D = string.byte( Data, 19, 22 );
            local E, F, G, H = string.byte( Data, 23, 26 );

            if ( A and H ) then
                local Width = A + B * 256 + C * 65536 + D * 16777216;
                local Height = math.abs( E + F * 256 + G * 65536 + H * 16777216 );
                return Height > 0 and math.clamp( Width / Height, 0.25, 4 ) or 1;
            end
        end

        return 1;
    end

    local function CreateCustomCharmModel( Name, Asset, Aspect )
        local Model = CharmTemplate : Clone( );
        Model.Name = Name;
        local Extra = Model : FindFirstChild( "Extra" );

        if ( not Extra ) then
            Extra = Instance.new( "Model" );
            Extra.Name = "Extra";
            Extra.Parent = Model;
        else
            Extra : ClearAllChildren( );
        end

        Aspect = tonumber( Aspect ) or 1;
        local Width = Aspect >= 1 and 0.12 or 0.12 * Aspect;
        local Height = Aspect >= 1 and 0.12 / Aspect or 0.12;
        local Plate = Instance.new( "Part" );
        Plate.Name = "Image";
        Plate.Size = Vector3.new( Width, Height, 0.002 );
        Plate.CFrame = Model.Primary.CFrame;
        Plate.Anchored = true;
        Plate.CanCollide = false;
        Plate.CanQuery = false;
        Plate.CanTouch = false;
        Plate.CastShadow = false;
        Plate.Massless = true;
        Plate.Material = Enum.Material.SmoothPlastic;
        Plate.Transparency = 1;
        Plate.Parent = Extra;

        if ( Asset ) then
            for _, Face in { Enum.NormalId.Front, Enum.NormalId.Back } do
                local Decal = Instance.new( "Decal" );
                Decal.Name = "Image";
                Decal.Face = Face;
                Decal.Texture = Asset;
                Decal.Transparency = 0;
                Decal.Parent = Plate;
            end
        end

        return Model;
    end

    local ExistingEmptyCharm = CharmAssets : FindFirstChild( EmptyCharmPreviewId );

    if ( ExistingEmptyCharm ) then
        ExistingEmptyCharm : Destroy( );
    end

    local EmptyCharmPreviewModel = CreateCustomCharmModel( EmptyCharmPreviewId );
    EmptyCharmPreviewModel.Parent = CharmAssets;
    local EmptyCharmPreviewData = {
        Type = "Charm";
        CustomCharm = true;
        Hidden = true;
        DisplayName = "";
        Image = "";
        ImageScale = 1;
        Rarity = "Legendary";
    };

    CosmeticLibrary.Cosmetics[ EmptyWrapPreviewId ] = EmptyWrapPreviewData;
    CosmeticLibrary.Cosmetics[ EmptyCharmPreviewId ] = EmptyCharmPreviewData;

    CosmeticChanger.CustomWrapFolder = CustomWrapFolder;
    CosmeticChanger.CustomCharmFolder = CustomCharmFolder;
    CosmeticChanger.EmptyWrapPreviewId = EmptyWrapPreviewId;
    CosmeticChanger.EmptyCharmPreviewId = EmptyCharmPreviewId;

    local function UnregisterCustomWrap( Entry )
        if ( CosmeticLibrary.Cosmetics[ Entry.Id ] == Entry.Data ) then
            CosmeticLibrary.Cosmetics[ Entry.Id ] = nil;
        end

        if ( Entry.TextureFolder and Entry.TextureFolder.Parent ) then
            Entry.TextureFolder : Destroy( );
        end

    end

    local function UnregisterCustomCharm( Entry )
        if ( CosmeticLibrary.Cosmetics[ Entry.Id ] == Entry.Data ) then
            CosmeticLibrary.Cosmetics[ Entry.Id ] = nil;
        end

        if ( Entry.Model and Entry.Model.Parent ) then
            Entry.Model : Destroy( );
        end
    end

    local function UnregisterCustomSkin( Entry )
        if ( CosmeticLibrary.Cosmetics[ Entry.Id ] == Entry.Data ) then
            CosmeticLibrary.Cosmetics[ Entry.Id ] = nil;
        end

        if ( ItemLibrary.ViewModels[ Entry.Id ] == Entry.ViewModelData ) then
            ItemLibrary.ViewModels[ Entry.Id ] = Entry.PreviousViewModelData;
        end

        if ( Entry.Model and Entry.Model.Parent ) then
            Entry.Model : Destroy( );
        end
    end

    function CosmeticChanger : GetCustomWraps( )
        return self.CustomWraps;
    end

    function CosmeticChanger : GetCustomCharms( )
        return self.CustomCharms;
    end

    function CosmeticChanger : GetCustomSkins( WeaponName )
        local Results = { };

        for _, Entry in self.CustomSkins do
            if ( not WeaponName or Entry.WeaponName == WeaponName ) then
                Results[ #Results + 1 ] = Entry;
            end
        end

        return Results;
    end

    function CosmeticChanger : RegisterCustomSkin( WeaponName, RawAssetId )
        local AssetId = tostring( RawAssetId or "" ) : match( "(%d+)" );

        if ( type( WeaponName ) ~= "string" or WeaponName == "" or not AssetId ) then
            return;
        end

        local Id = CustomSkinPrefix .. WeaponName .. "__" .. AssetId;

        if ( self.CustomSkinById[ Id ] ) then
            return self.CustomSkinById[ Id ];
        end

        local WeaponsFolder = ViewModelAssets : FindFirstChild( "Weapons" );
        local BaseModel = WeaponsFolder and WeaponsFolder : FindFirstChild( WeaponName ) or ViewModelAssets : FindFirstChild( WeaponName, true );

        if ( not BaseModel or not BaseModel:IsA( "Model" ) ) then
            return;
        end

        local Asset = "rbxassetid://" .. AssetId;
        local Model = BaseModel : Clone( );
        Model.Name = Id;

        for _, Object in Model : GetDescendants( ) do
            if ( Object:IsA( "MeshPart" ) ) then
                Object.TextureID = Asset;
            elseif ( Object:IsA( "SpecialMesh" ) ) then
                Object.TextureId = Asset;
            elseif ( Object:IsA( "Decal" ) or Object:IsA( "Texture" ) ) then
                Object.Texture = Asset;
            elseif ( Object:IsA( "SurfaceAppearance" ) ) then
                pcall( function( ) Object.ColorMap = Asset; end );
            end
        end

        Model.Parent = CustomSkinModels;
        local BaseViewModelData = ItemLibrary.ViewModels[ WeaponName ] or { };
        local ViewModelData = { };

        for Key, Value in BaseViewModelData do
            ViewModelData[ Key ] = Value;
        end

        ViewModelData.Image = Asset;
        ViewModelData.ImageHighResolution = Asset;
        local Data = {
            Type = "Skin";
            CustomSkin = true;
            ItemName = WeaponName;
            DisplayName = "Custom " .. AssetId;
            Image = Asset;
            ImageHighResolution = Asset;
            ImageScale = 1;
            Rarity = "Legendary";
        };
        local Entry = {
            Id = Id;
            Name = Data.DisplayName;
            WeaponName = WeaponName;
            AssetId = AssetId;
            Asset = Asset;
            Data = Data;
            Model = Model;
            ViewModelData = ViewModelData;
            PreviousViewModelData = ItemLibrary.ViewModels[ Id ];
        };

        ItemLibrary.ViewModels[ Id ] = ViewModelData;
        CosmeticLibrary.Cosmetics[ Id ] = Data;
        self.CustomSkins[ #self.CustomSkins + 1 ] = Entry;
        self.CustomSkinById[ Id ] = Entry;
        local Saved = getgenv().cosmetic_changer.CustomSkinAssets;
        Saved[ WeaponName ] = Saved[ WeaponName ] or { };
        Saved[ WeaponName ][ AssetId ] = true;
        return Entry;
    end

    function CosmeticChanger : ReloadCustomWraps( )
        if ( not isfolder( CustomWrapFolder ) ) then
            local Created = pcall( makefolder, CustomWrapFolder );

            if ( not Created ) then
                return false, 0, false;
            end
        end

        local Listed, Files = pcall( listfiles, CustomWrapFolder );

        if ( not Listed or type( Files ) ~= "table" ) then
            return false, 0, false;
        end

        table.sort( Files );

        for _, Entry in self.CustomWraps do
            UnregisterCustomWrap( Entry );
        end

        table.clear( self.CustomWraps );
        table.clear( self.CustomWrapById );

        for _, Path in Files do
            local FileName = type( Path ) == "string" and Path : match( "([^/\\]+)$" );
            local Extension = FileName and FileName : match( "%.([^%.]+)$" );

            if ( not FileName or not Extension or not SupportedWrapExtensions[ string.lower( Extension ) ] ) then
                continue;
            end

            local Loaded, Asset = pcall( getcustomasset, Path );

            if ( not Loaded or type( Asset ) ~= "string" or Asset == "" ) then
                continue;
            end

            local DisplayName = FileName : gsub( "%.[^%.]+$", "" );
            local Id = CustomWrapPrefix .. FileName;
            local TextureName = Id;
            local ExistingFolder = WrapTextures : FindFirstChild( TextureName );

            if ( ExistingFolder ) then
                ExistingFolder : Destroy( );
            end

            local TextureFolder = Instance.new( "Folder" );
            TextureFolder.Name = TextureName;
            TextureFolder.Parent = WrapTextures;

            for _, Face in Enum.NormalId : GetEnumItems( ) do
                local Decal = Instance.new( "Decal" );
                Decal.Name = "Texture";
                Decal.Face = Face;
                Decal.Texture = Asset;
                Decal.Parent = TextureFolder;
            end

            local WrapGroups = { };

            for Group = 1, 3 do
                WrapGroups[ Group ] = NewWrapGroup( Color3.new( 1, 1, 1 ), TextureName );
            end

            local Data = {
                Type = "Wrap";
                CustomWrap = true;
                DisplayName = DisplayName;
                Image = Asset;
                ImageHighResolution = Asset;
                ImageScale = 1;
                Rarity = "Legendary";
                Description = "Loaded from " .. CustomWrapFolder;
                WrapGroups = WrapGroups;
            };
            local Entry = {
                Id = Id;
                Name = DisplayName;
                Path = Path;
                Asset = Asset;
                Data = Data;
                TextureFolder = TextureFolder;
            };

            CosmeticLibrary.Cosmetics[ Id ] = Data;
            self.CustomWraps[ #self.CustomWraps + 1 ] = Entry;
            self.CustomWrapById[ Id ] = Entry;
        end

        local ClearedSelection = false;

        for WeaponName, Choice in self.Selections.Wrap do
            if ( type( Choice ) == "string" and string.sub( Choice, 1, #CustomWrapPrefix ) == CustomWrapPrefix and not self.CustomWrapById[ Choice ] ) then
                self.Selections.Wrap[ WeaponName ] = "none";
                self.RandomChoices.Wrap[ WeaponName ] = nil;
                ClearedSelection = true;
            end
        end

        for WeaponName, Choice in self.RandomChoices.Wrap do
            if ( type( Choice ) == "string" and string.sub( Choice, 1, #CustomWrapPrefix ) == CustomWrapPrefix and not self.CustomWrapById[ Choice ] ) then
                self.RandomChoices.Wrap[ WeaponName ] = nil;
            end
        end

        return true, #self.CustomWraps, ClearedSelection;
    end

    function CosmeticChanger : ReloadCustomCharms( )
        if ( not isfolder( CustomCharmFolder ) ) then
            local Created = pcall( makefolder, CustomCharmFolder );

            if ( not Created ) then
                return false, 0, false;
            end
        end

        local Listed, Files = pcall( listfiles, CustomCharmFolder );

        if ( not Listed or type( Files ) ~= "table" ) then
            return false, 0, false;
        end

        table.sort( Files );

        for _, Entry in self.CustomCharms do
            UnregisterCustomCharm( Entry );
        end

        table.clear( self.CustomCharms );
        table.clear( self.CustomCharmById );

        for _, Path in Files do
            local FileName = type( Path ) == "string" and Path : match( "([^/\\]+)$" );
            local Extension = FileName and FileName : match( "%.([^%.]+)$" );

            if ( not FileName or not Extension or not SupportedWrapExtensions[ string.lower( Extension ) ] ) then
                continue;
            end

            local Loaded, Asset = pcall( getcustomasset, Path );

            if ( not Loaded or type( Asset ) ~= "string" or Asset == "" ) then
                continue;
            end

            local DisplayName = FileName : gsub( "%.[^%.]+$", "" );
            local Id = CustomCharmPrefix .. FileName;
            local ExistingModel = CharmAssets : FindFirstChild( Id );

            if ( ExistingModel ) then
                ExistingModel : Destroy( );
            end

            local Model = CreateCustomCharmModel( Id, Asset, GetCustomImageAspect( Path ) );
            Model.Parent = CharmAssets;
            local Data = {
                Type = "Charm";
                CustomCharm = true;
                DisplayName = DisplayName;
                Image = Asset;
                ImageHighResolution = Asset;
                ImageScale = 1;
                Rarity = "Legendary";
                Description = "Loaded from " .. CustomCharmFolder;
            };
            local Entry = {
                Id = Id;
                Name = DisplayName;
                Path = Path;
                Asset = Asset;
                Data = Data;
                Model = Model;
            };

            CosmeticLibrary.Cosmetics[ Id ] = Data;
            self.CustomCharms[ #self.CustomCharms + 1 ] = Entry;
            self.CustomCharmById[ Id ] = Entry;
        end

        local ClearedSelection = false;

        for WeaponName, Choice in self.Selections.Charm do
            if ( type( Choice ) == "string" and string.sub( Choice, 1, #CustomCharmPrefix ) == CustomCharmPrefix and not self.CustomCharmById[ Choice ] ) then
                self.Selections.Charm[ WeaponName ] = "none";
                self.RandomChoices.Charm[ WeaponName ] = nil;
                ClearedSelection = true;
            end
        end

        for WeaponName, Choice in self.RandomChoices.Charm do
            if ( type( Choice ) == "string" and string.sub( Choice, 1, #CustomCharmPrefix ) == CustomCharmPrefix and not self.CustomCharmById[ Choice ] ) then
                self.RandomChoices.Charm[ WeaponName ] = nil;
            end
        end

        return true, #self.CustomCharms, ClearedSelection;
    end

    CosmeticChanger : ReloadCustomWraps( );
    CosmeticChanger : ReloadCustomCharms( );

    for WeaponName, Assets in getgenv().cosmetic_changer.CustomSkinAssets do
        for AssetId, Enabled in Assets do
            if ( Enabled ) then
                CosmeticChanger : RegisterCustomSkin( WeaponName, AssetId );
            end
        end
    end

    local CosmeticOptions = { Skin = { }, Wrap = { }, Charm = { }, Finisher = { } };

    for Name, Data in CosmeticLibrary.Cosmetics do
        if ( type( Name ) ~= "string" or type( Data ) ~= "table" or Name == "none" or Name == "random" or Name == "MISSING_WRAP" ) then
            continue;
        end

        local RawType = Data.Type;
        local Category = Categories[ RawType ] and RawType or ( type( RawType ) == "string" and ( { skin = "Skin", wrap = "Wrap", charm = "Charm", finisher = "Finisher" } )[ string.lower( RawType ) ] );

        if ( not Category or ( Data.Hidden and Category ~= "Wrap" and Category ~= "Finisher" ) or ( Category == "Charm" and string.match( Name, "^Season %d+" ) ) ) then
            continue;
        end

        if ( Category == "Skin" ) then
            if ( Data.CustomSkin ) then
                continue;
            end

            local WeaponName = Data.ItemName;

            if ( type( WeaponName ) ~= "string" or WeaponName == "" ) then
                continue;
            end

            CosmeticOptions.Skin[ WeaponName ] = CosmeticOptions.Skin[ WeaponName ] or { };
            table.insert( CosmeticOptions.Skin[ WeaponName ], Name );
        elseif not Data.CustomWrap and not Data.CustomCharm then
            table.insert( CosmeticOptions[ Category ], Name );
        end
    end

    local function GetOptions( WeaponName, Category )
        if ( Category == "Skin" ) then
            return CosmeticOptions.Skin[ WeaponName ];
        end

        return CosmeticOptions[ Category ];
    end

    local function PickRandom( Options, Current )
        if ( not Options or #Options == 0 ) then
            return;
        end

        local CurrentIndex = #Options > 1 and table.find( Options, Current );
        local Index = math.random( #Options - ( CurrentIndex and 1 or 0 ) );

        if ( CurrentIndex and Index >= CurrentIndex ) then
            Index += 1;
        end

        return Options[ Index ];
    end

    local function GetBaseWeaponName( WeaponName )
        local Data = type( WeaponName ) == "string" and CosmeticLibrary.Cosmetics[ WeaponName ];

        if ( type( Data ) == "table" and type( Data.ItemName ) == "string" and string.lower( tostring( Data.Type ) ) == "skin" ) then
            return Data.ItemName;
        end

        return WeaponName;
    end

    function CosmeticChanger : GetSelection( WeaponName, Category )
        if ( not Categories[ Category ] or type( WeaponName ) ~= "string" ) then
            return;
        end

        WeaponName = GetBaseWeaponName( WeaponName );

        local Selection = self.Selections[ Category ][ WeaponName ];

        if ( Selection ~= "random" ) then
            return Selection;
        end

        local Choices = self.RandomChoices[ Category ];

        if ( Choices[ WeaponName ] == nil ) then
            Choices[ WeaponName ] = PickRandom( GetOptions( WeaponName, Category ) ) or "none";
        end

        return Choices[ WeaponName ];
    end

    function CosmeticChanger : CreateCosmeticRecord( Name, Category )
        local Record = { Name = Name };

        if ( Category == "Wrap" and self.InvertWrap ) then
            Record.Inverted = true;
        end

        return Record;
    end

    function CosmeticChanger : SetWrapInverted( State, WeaponName )
        State = State == true;

        if ( self.InvertWrap == State ) then
            return true;
        end

        local Previous = self.InvertWrap;
        self.InvertWrap = State;
        getgenv().cosmetic_changer.InvertWrap = State;
        local Success, Refreshed = pcall( self.Refresh, self, WeaponName );

        if ( not Success or not Refreshed ) then
            self.InvertWrap = Previous;
            getgenv().cosmetic_changer.InvertWrap = Previous;
            pcall( self.Refresh, self, WeaponName );
            return false;
        end

        return true;
    end

    function CosmeticChanger : ApplyCustomWrapToModel( Model, WeaponName )
        if ( typeof( Model ) ~= "Instance" ) then
            return false;
        end

        local Choice = self : GetSelection( WeaponName, "Wrap" );
        local Entry = Choice and self.CustomWrapById[ Choice ];

        for _, Decal in Model : QueryDescendants( "Decal" ) do
            if ( Decal:GetAttribute( "EteritumCustomWrap" ) or ( Entry and Decal.Texture == Entry.Asset ) ) then
                Decal : Destroy( );
            end
        end

        if ( not Entry ) then
            return false;
        end

        local Parts = { };

        for _, Part in Model : QueryDescendants( "BasePart" ) do
            if ( Part:GetAttribute( "WrapGroup" ) ~= nil and Part.Transparency < 1 ) then
                Parts[ #Parts + 1 ] = Part;
            end
        end

        if ( #Parts == 0 ) then
            for _, Part in Model : QueryDescendants( "MeshPart" ) do
                if ( Part.Transparency < 1 ) then
                    Parts[ #Parts + 1 ] = Part;
                end
            end
        end

        for _, Part in Parts do
            for _, Face in Enum.NormalId : GetEnumItems( ) do
                local Decal = Instance.new( "Decal" );
                Decal.Name = "EteritumCustomWrap";
                Decal.Face = Face;
                Decal.Texture = Entry.Asset;
                Decal:SetAttribute( "EteritumCustomWrap", true );
                Decal.Parent = Part;
            end
        end

        return #Parts > 0;
    end

    function CosmeticChanger : Refresh( WeaponName )
        local Fighter = FighterController.LocalFighter;

        if ( not Fighter ) then
            return true;
        end

        local Items, Seen = { }, { };

        for _, Item in Fighter.Items or { } do
            if ( type( Item ) ~= "table" or Seen[ Item ] ) then
                continue;
            end

            Seen[ Item ] = true;
            Items[ #Items + 1 ] = Item;
        end

        if ( Fighter.EquippedItem and not Seen[ Fighter.EquippedItem ] ) then
            Items[ #Items + 1 ] = Fighter.EquippedItem;
        end

        for _, Item in Items do
            local Owner = Item.ClientFighter;
            local Name = Item.Name or ( Item.Data and Item.Data.Name );
            local Cosmetic = CosmeticLibrary.Cosmetics[ Name ];
            Name = ( Cosmetic and Cosmetic.ItemName ) or Name;

            if ( not Owner or ( Owner ~= Fighter and not Owner.IsLocalPlayer ) or ( WeaponName and Name ~= WeaponName ) ) then
                continue;
            end

            local Previous = Item.ViewModel;

            if ( not Previous or Previous._destroyed or not Previous.Model ) then
                continue;
            end

            local Serial = self.Originals[ Item ];

            if ( not Serial ) then
                local Original = Previous : Serialize( );

                if ( type( Original[ DataKey ] ) ~= "table" ) then
                    continue;
                end

                Serial = { };

                for Key, Value in Original do
                    Serial[ Key ] = Value;
                end

                Serial[ DataKey ] = { };

                for Key, Value in Original[ DataKey ] do
                    Serial[ DataKey ][ Key ] = Value;
                end

                self.Originals[ Item ] = Serial;
            end

            local Input = { };

            for Key, Value in Serial do
                Input[ Key ] = Value;
            end

            Input[ DataKey ] = { };

            for Key, Value in Serial[ DataKey ] do
                Input[ DataKey ][ Key ] = Value;
            end

            local Parent, Pivot = Previous.Model.Parent, Previous.Model : GetPivot( );
            local Replacement;
            self.Refreshing[ Item ] = true;
            local Identity = getthreadidentity( );
            setthreadidentity( 2 );

            local Success, Reason = pcall( function( )
                Replacement = ClientItem._CreateViewModel( Item, Input );

                if ( not Replacement or not Replacement.Model ) then
                    return;
                end

                Replacement : SetArmsData( Owner : GetArmsData( ) );
                Replacement : SetParent( Parent );
                Replacement : SetCFrame( Pivot );
                Item.ViewModel = Replacement;

                if ( Item.IsEquipped or Owner.EquippedItem == Item ) then
                    Replacement : Equip( );
                    Replacement : SetAiming( Item : Get( "IsAiming" ) == true );
                end

                self : ApplyCustomWrapToModel( Replacement.Model, Name );
            end );

            setthreadidentity( Identity );
            self.Refreshing[ Item ] = nil;

            if ( not Success or not Replacement or not Replacement.Model ) then
                Item.ViewModel = Previous;

                if ( Replacement and Replacement ~= Previous ) then
                    pcall( Replacement.Destroy, Replacement );
                end

                self.LastError = Reason;
                return false;
            end

            pcall( Previous.Destroy, Previous );
            self.LastWeapon = Name;
        end

        local Interface = Fighter.FighterInterface;
        local Hotbar = Interface and Interface.Hotbar;

        if ( Hotbar ) then
            for _, Slot in Hotbar._hotbar_slots or { } do
                pcall( Slot._Setup, Slot );
            end

            Hotbar : UpdateVisuals( );
            Hotbar : UpdateLayouts( );
        end

        for _, Item in Items do
            local Frame = Item.ItemInterface and Item.ItemInterface.Frame;

            if ( not Frame ) then
                continue;
            end

            for _, Connection in GetConnections( Frame : GetPropertyChangedSignal( "AbsoluteSize" ) ) do
                local Callback = Connection.Function;

                if ( type( Callback ) ~= "function" ) then
                    continue;
                end

                local Success, Protos = pcall( GetProtos, Callback );

                if ( not Success or #Protos ~= 0 ) then
                    continue;
                end

                pcall( Callback );
            end
        end

        local Signal = PlayerData : GetDataChangedSignal( "WeaponInventory" );
        pcall( Signal.Fire, Signal, PlayerData : Get( "WeaponInventory" ), "WeaponInventory" );

        return true;
    end

    function CosmeticChanger : Apply( WeaponName, Category, Name )
        if ( not self.Enabled or not Categories[ Category ] or type( WeaponName ) ~= "string" ) then
            return false;
        end

        local Data = CosmeticLibrary.Cosmetics[ Name ];

        if ( Name ~= "none" and Name ~= "random" and ( not Data or Name == "MISSING_WRAP" or ( Data.Hidden and Category ~= "Wrap" and Category ~= "Finisher" ) or string.lower( tostring( Data.Type ) ) ~= string.lower( Category ) ) ) then
            return false;
        end

        if ( Name ~= "none" and Name ~= "random" and Category == "Skin" and Data.ItemName ~= WeaponName ) then
            return false;
        end

        local Previous = self.Selections[ Category ][ WeaponName ];
        local Current = self : GetSelection( WeaponName, Category );
        local PreviousChoice = self.RandomChoices[ Category ][ WeaponName ];
        local Choice;

        if ( Name == "random" ) then
            Choice = PickRandom( GetOptions( WeaponName, Category ), Current );

            if ( not Choice ) then
                return false;
            end
        end

        self.Selections[ Category ][ WeaponName ] = Name;
        self.RandomChoices[ Category ][ WeaponName ] = Choice;

        if ( Category == "Finisher" ) then
            self.LastWeapon = WeaponName;
            return true;
        end

        local Success, Refreshed = pcall( self.Refresh, self, WeaponName );

        if ( not Success or not Refreshed ) then
            self.Selections[ Category ][ WeaponName ] = Previous;
            self.RandomChoices[ Category ][ WeaponName ] = PreviousChoice;
            pcall( self.Refresh, self, WeaponName );
            return false;
        end

        return true;
    end

    function CosmeticChanger : RerollRandom( )
        if ( not self.Enabled ) then
            return false;
        end

        local Changes = { };

        for Category in Categories do
            for WeaponName, Selection in self.Selections[ Category ] do
                if ( Selection ~= "random" ) then
                    continue;
                end

                local Previous = self.RandomChoices[ Category ][ WeaponName ];
                local Choice = PickRandom( GetOptions( WeaponName, Category ), Previous ) or "none";

                if ( Choice ~= Previous ) then
                    table.insert( Changes, { Category = Category, WeaponName = WeaponName, Previous = Previous } );
                    self.RandomChoices[ Category ][ WeaponName ] = Choice;
                end
            end
        end

        if ( #Changes == 0 ) then
            return true, 0;
        end

        local Success, Refreshed = pcall( self.Refresh, self );

        if ( not Success or not Refreshed ) then
            for _, Change in Changes do
                self.RandomChoices[ Change.Category ][ Change.WeaponName ] = Change.Previous;
            end

            pcall( self.Refresh, self );
            return false;
        end

        if ( self.OnChanged ) then
            pcall( self.OnChanged );
        end

        return true, #Changes;
    end

    function CosmeticChanger : RandomizeAll( WeaponNames, SelectedCategories )
        if ( not self.Enabled or type( WeaponNames ) ~= "table" or type( SelectedCategories ) ~= "table" ) then
            return false, "Cosmetic changer unavailable";
        end

        local Enabled = { };

        for _, Category in SelectedCategories do
            if ( Categories[ Category ] ) then
                Enabled[ Category ] = true;
            end
        end

        if ( not next( Enabled ) ) then
            return false, "Select at least one cosmetic type";
        end

        local Changes, Seen = { }, { };

        for _, WeaponName in WeaponNames do
            if ( type( WeaponName ) ~= "string" or WeaponName == "" or WeaponName == "MISSING_WEAPON" or Seen[ WeaponName ] ) then
                continue;
            end

            Seen[ WeaponName ] = true;

            for Category in Enabled do
                local Pool = GetOptions( WeaponName, Category );

                if ( not Pool or #Pool == 0 ) then
                    continue;
                end

                local Previous = self.Selections[ Category ][ WeaponName ];
                local Name = PickRandom( Pool, self : GetSelection( WeaponName, Category ) );

                if ( Name ~= Previous ) then
                    table.insert( Changes, { WeaponName = WeaponName, Category = Category, Previous = Previous, PreviousChoice = self.RandomChoices[ Category ][ WeaponName ] } );
                    self.Selections[ Category ][ WeaponName ] = Name;
                    self.RandomChoices[ Category ][ WeaponName ] = nil;
                end
            end
        end

        if ( #Changes == 0 ) then
            return true, 0;
        end

        self.LastError = nil;
        local Success, Refreshed = pcall( self.Refresh, self );

        if ( not Success or not Refreshed ) then
            local Message = ( Success and self.LastError or Refreshed ) or "Could not randomize cosmetics";

            for _, Change in Changes do
                self.Selections[ Change.Category ][ Change.WeaponName ] = Change.Previous;
                self.RandomChoices[ Change.Category ][ Change.WeaponName ] = Change.PreviousChoice;
            end

            pcall( self.Refresh, self );
            return false, tostring( Message );
        end

        return true, #Changes;
    end

    function CosmeticChanger : Reset( )
        for Name in Categories do
            table.clear( self.Selections[ Name ] );
            table.clear( self.RandomChoices[ Name ] );
        end

        return self : Refresh( );
    end

    function CosmeticChanger : Destroy( )
        self.Enabled = false;
        self.OnChanged = nil;

        if ( RespawnConnection ) then
            RespawnConnection : Disconnect( );
            RespawnConnection = nil;
        end
        self : Refresh( );

        for _, Entry in self.CustomWraps do
            UnregisterCustomWrap( Entry );
        end

        for _, Entry in self.CustomCharms do
            UnregisterCustomCharm( Entry );
        end

        for _, Entry in self.CustomSkins do
            UnregisterCustomSkin( Entry );
        end

        table.clear( self.CustomWraps );
        table.clear( self.CustomWrapById );
        table.clear( self.CustomCharms );
        table.clear( self.CustomCharmById );
        table.clear( self.CustomSkins );
        table.clear( self.CustomSkinById );

        if ( CosmeticLibrary.Cosmetics[ EmptyWrapPreviewId ] == EmptyWrapPreviewData ) then
            CosmeticLibrary.Cosmetics[ EmptyWrapPreviewId ] = PreviousEmptyWrapPreview;
        end

        if ( CosmeticLibrary.Cosmetics[ EmptyCharmPreviewId ] == EmptyCharmPreviewData ) then
            CosmeticLibrary.Cosmetics[ EmptyCharmPreviewId ] = PreviousEmptyCharmPreview;
        end

        if ( EmptyCharmPreviewModel.Parent ) then
            EmptyCharmPreviewModel : Destroy( );
        end

        if ( CustomSkinModels.Parent ) then
            CustomSkinModels : Destroy( );
        end

        for Index = #Restores, 1, -1 do
            local Entry = Restores[ Index ];
            HookFunction( Entry[ 1 ], Entry[ 2 ] );
        end

        table.clear( self.Originals );
        table.clear( self.Refreshing );
    end

    do
        local Target = PlayerData.Get;
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, Index, ... )
            local Source = Old( Self, Index, ... );

            if ( not CosmeticChanger.Enabled or Self ~= PlayerData or Index ~= "WeaponInventory" or type( Source ) ~= "table" ) then
                return Source;
            end

            local Result = { };
            local Selections = CosmeticChanger.Selections;

            for Index, WeaponData in Source do
                Result[ Index ] = WeaponData;

                if ( type( WeaponData ) ~= "table" or not WeaponData.Name ) then
                    continue;
                end

                local Name = GetBaseWeaponName( WeaponData.Name );

                if ( Selections.Skin[ Name ] == nil and Selections.Wrap[ Name ] == nil and Selections.Charm[ Name ] == nil and Selections.Finisher[ Name ] == nil ) then
                    continue;
                end

                local Entry = { };

                for Key, Value in WeaponData do
                    Entry[ Key ] = Value;
                end

                for Category in Categories do
                    local Choice = CosmeticChanger : GetSelection( Name, Category );

                    if ( Choice == nil ) then
                        continue;
                    end

                    Entry[ Category ] = nil;

                    if ( Choice == "none" ) then
                        continue;
                    end

                    local Record = { };

                    if ( type( WeaponData[ Category ] ) == "table" ) then
                        for Key, Value in WeaponData[ Category ] do
                            Record[ Key ] = Value;
                        end
                    end

                    Record.Name = Choice == "random" and "RANDOM_COSMETIC" or Choice;

                    if ( Category == "Wrap" and CosmeticChanger.InvertWrap ) then
                        Record.Inverted = true;
                    else
                        Record.Inverted = nil;
                    end

                    Entry[ Category ] = Record;
                end

                Result[ Index ] = Entry;
            end

            return Result;
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end

    do
        local Target = PlayerData.GetWeaponData;
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, WeaponName, ... )
            local Source = Old( Self, WeaponName, ... );

            if ( not CosmeticChanger.Enabled or Self ~= PlayerData or type( WeaponName ) ~= "string" ) then
                return Source;
            end

            local Name = GetBaseWeaponName( WeaponName );

            if ( CosmeticChanger.Selections.Skin[ Name ] == nil and CosmeticChanger.Selections.Wrap[ Name ] == nil and CosmeticChanger.Selections.Charm[ Name ] == nil and CosmeticChanger.Selections.Finisher[ Name ] == nil ) then
                return Source;
            end

            local Result = { Name = Name };

            if ( type( Source ) == "table" ) then
                for Key, Value in Source do
                    Result[ Key ] = Value;
                end

                Result.Name = Name;
            end

            for Category in Categories do
                local Choice = CosmeticChanger : GetSelection( Name, Category );

                if ( Choice ~= nil ) then
                    Result[ Category ] = Choice == "none" and nil or CosmeticChanger : CreateCosmeticRecord( Choice, Category );
                end
            end

            return Result;
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end

    for _, Target in { ClientItem.GetWrap, ClientViewModel.GetWrap } do
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, ... )
            local Item = Self.ClientItem or Self;
            local Fighter = Item.ClientFighter;
            local Name = Item.Name or ( Item.Data and Item.Data.Name );

            if ( not CosmeticChanger.Enabled or not Fighter or ( Fighter ~= FighterController.LocalFighter and not Fighter.IsLocalPlayer ) ) then
                return Old( Self, ... );
            end

            local Choice = CosmeticChanger : GetSelection( Name, "Wrap" );

            if ( Choice == nil ) then
                return Old( Self, ... );
            end

            if ( Choice == "none" ) then
                return;
            end

            return CosmeticChanger : CreateCosmeticRecord( Choice, "Wrap" );
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end


    do
        local Target = ClientItem._CreateViewModel;
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, Serial, ... )
            local Fighter = Self.ClientFighter;
            local Name = Self.Name or ( Self.Data and Self.Data.Name );
            local Data = type( Serial ) == "table" and Serial[ DataKey ];

            if ( not CosmeticChanger.Enabled or not Fighter or ( Fighter ~= FighterController.LocalFighter and not Fighter.IsLocalPlayer ) or type( Data ) ~= "table" ) then
                return Old( Self, Serial, ... );
            end

            local Input = { };

            for Key, Value in Serial do
                Input[ Key ] = Value;
            end

            Input[ DataKey ] = { };

            for Key, Value in Data do
                Input[ DataKey ][ Key ] = Value;
            end

            if ( not CosmeticChanger.Refreshing[ Self ] ) then
                CosmeticChanger.Originals[ Self ] = Input;

                local Snapshot = { };

                for Key, Value in Input do
                    Snapshot[ Key ] = Value;
                end

                Snapshot[ DataKey ] = { };

                for Key, Value in Data do
                    Snapshot[ DataKey ][ Key ] = Value;
                end

                CosmeticChanger.Originals[ Self ] = Snapshot;
            end

            local Skin = CosmeticChanger : GetSelection( Name, "Skin" );

            if ( Skin ~= nil ) then
                Input[ DataKey ][ NameKey ] = Skin == "none" and Name or Skin;
            end

            for _, Pair in { { "Wrap", WrapKey }, { "Charm", CharmKey } } do
                local Choice = CosmeticChanger : GetSelection( Name, Pair[ 1 ] );

                if ( Choice == nil ) then
                    continue;
                end

                Input[ DataKey ][ Pair[ 2 ] ] = nil;

                if ( Choice ~= "none" ) then
                    Input[ DataKey ][ Pair[ 2 ] ] = CosmeticChanger : CreateCosmeticRecord( Choice, Pair[ 1 ] );
                end
            end

            local Model = Old( Self, Input, ... );

            if ( Model ) then
                Model : SetArmsData( Fighter : GetArmsData( ) );
                CosmeticChanger : ApplyCustomWrapToModel( Model.Model, Name );

                task.defer( function( )
                    if ( Model.Model and not Model._destroyed ) then
                        pcall( CosmeticChanger.ApplyCustomWrapToModel, CosmeticChanger, Model.Model, Name );
                    end
                end );
            end

            return Model;
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end

    do
        local Target = ClientItem.GetViewModelDetails;
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, ... )
            local Source = Old( Self, ... );
            local Fighter = Self.ClientFighter;
            local Name = Self.Name or ( Self.Data and Self.Data.Name );

            if ( not CosmeticChanger.Enabled or not Fighter or ( Fighter ~= FighterController.LocalFighter and not Fighter.IsLocalPlayer ) or type( Source ) ~= "table" ) then
                return Source;
            end

            local Result = { };

            for Key, Value in Source do
                Result[ Key ] = Value;
            end

            local Skin = CosmeticChanger : GetSelection( Name, "Skin" );

            if ( Skin ~= nil ) then
                Result.ViewModelName = Skin == "none" and Name or Skin;
            end

            for _, Category in { "Wrap", "Charm" } do
                local Choice = CosmeticChanger : GetSelection( Name, Category );

                if ( Choice == nil ) then
                    continue;
                end

                Result[ Category ] = nil;

                if ( Choice ~= "none" ) then
                    Result[ Category ] = CosmeticChanger : CreateCosmeticRecord( Choice, Category );
                end
            end

            return Result;
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end

    local FinisherMap, FinisherOn = { }, { };

    local function SyncFinisher( WeaponName )
        local Name = CosmeticChanger.Selections.Finisher[ WeaponName ];
        local Resolved = Name == "random" and CosmeticChanger.RandomChoices.Finisher[ WeaponName ] or Name;
        local Cleared = Resolved == nil or Resolved == "" or Resolved == "default" or Resolved == "none";
        FinisherMap[ WeaponName ] = not Cleared and Resolved or nil;
        FinisherOn[ WeaponName ] = not Cleared or nil;
    end

    do
        local Target = ClientEntity.ReplicateFromServer;
        local Old; Old = HookFunction( Target, NewCClosure( function( Self, Method, ... )
            local Config = getgenv().eteritum;
            local Removal = Config and Config.removal;

            if ( Removal and ( ( Removal.remove_hurt_effect and Method == "HurtEffect" ) or ( Removal.remove_burn_effect and Method == "BurnEffect" ) ) ) then
                return;
            end

            if Method == 'FinisherEffect' and CosmeticChanger.Enabled then
                local Args = { ... }
                local FinisherName = Args[1]
                local AnimData = Args[2]
                local TargetPlayer = Args[3]
                local Serial = Args[4]
                local LocalFighter = FighterController and FighterController.LocalFighter
                local IsLocal = tostring(TargetPlayer) == LocalPlayer.Name or TargetPlayer == LocalPlayer or TargetPlayer == LocalPlayer.UserId or (LocalFighter and TargetPlayer == LocalFighter)

                if type(TargetPlayer) == 'table' then
                    IsLocal = IsLocal or TargetPlayer.Player == LocalPlayer or TargetPlayer.IsLocalPlayer == true or (LocalFighter and (TargetPlayer.ClientFighter == LocalFighter or TargetPlayer.Fighter == LocalFighter))
                end

                if IsLocal then
                    local Item = LocalFighter and LocalFighter.EquippedItem
                    if Item then
                        local WeaponName = type(Serial) == 'table' and (Serial.WeaponName or Serial.ItemName or Serial.Weapon) or Item.Name
                        local Cosmetic = WeaponName and CosmeticLibrary.Cosmetics[WeaponName]
                        WeaponName = (Cosmetic and Cosmetic.ItemName) or WeaponName
                        local CustomFinisher = WeaponName and CosmeticChanger:GetSelection(WeaponName, 'Finisher')
                        local FinishersModule = ReplicatedStorage.Modules:FindFirstChild('Finishers')
                        local TargetModule = FinishersModule and CustomFinisher and FinishersModule:FindFirstChild(CustomFinisher)
                        if TargetModule then
                            local VictimChar = Self.Model
                            if VictimChar then
                                VictimChar.Archivable = true
                                local Clone = VictimChar:Clone()
                                local CloneHumanoid = Clone:FindFirstChildOfClass('Humanoid')
                                local CloneRoot = Clone:FindFirstChild('HumanoidRootPart')
                                if CloneHumanoid and CloneRoot then
                                    CloneRoot.AssemblyLinearVelocity = Vector3.zero
                                    CloneHumanoid.Health = 0
                                    local CloneParts = {}
                                    for _, Part in Clone:GetChildren() do
                                        if Part:IsA('BasePart') then
                                            Part.CollisionGroup = 'Players'
                                            table.insert(CloneParts, Part)
                                        end
                                    end
                                    for I, Part1 in CloneParts do
                                        for J = I + 1, #CloneParts do
                                            local Constraint = Instance.new('NoCollisionConstraint')
                                            Constraint.Part0 = Part1
                                            Constraint.Parent = Part1
                                            Constraint.Part1 = CloneParts[J]
                                        end
                                    end
                                    Clone:PivotTo(VictimChar:GetPivot())
                                    Clone.Parent = VictimChar.Parent
                                    for _, Desc in VictimChar:GetDescendants() do
                                        if Desc:IsA('BasePart') then
                                            Desc.Transparency = 1
                                        elseif Desc:IsA('Decal') then
                                            Desc:Destroy()
                                        elseif Desc:IsA('BillboardGui') then
                                            Desc.Enabled = false
                                        end
                                    end
                                    local OldFin = Self._current_finisher
                                    if OldFin then
                                        pcall(function() OldFin:Destroy() end)
                                    end
                                    local FinisherClass = require(TargetModule)
                                    local FinisherInstance = FinisherClass.new(CloneHumanoid, AnimData, TargetPlayer)
                                    FinisherInstance:SetSerial(Serial)
                                    Self._current_finisher = FinisherInstance
                                    local CleanupConn
                                    CleanupConn = Clone.Destroying:Connect(function()
                                        if CleanupConn then
                                            CleanupConn:Disconnect()
                                            CleanupConn = nil
                                        end
                                        if Self._current_finisher == FinisherInstance then
                                            Self._current_finisher = nil
                                        end
                                        pcall(FinisherInstance.Destroy, FinisherInstance)
                                    end)
                                    task.spawn(function()
                                        pcall(FinisherInstance.Simulate, FinisherInstance)
                                        if Clone.Parent then
                                            game:GetService('Debris'):AddItem(Clone, 3)
                                        end
                                    end)
                                    return
                                end
                            end
                        end
                    end
                end
            end
            return Old(Self, Method, ...)
        end ) );
        Restores[ #Restores + 1 ] = { Target, Old };
    end

    RespawnConnection = LocalPlayer.CharacterAdded : Connect( function( Character )
        task.defer( function( )
            if ( CosmeticChanger.Enabled and LocalPlayer.Character == Character ) then
                CosmeticChanger : RerollRandom( );
            end
        end );
    end );

    Library.CosmeticChanger = CosmeticChanger;

    table.insert( Library.OnUnload, function( )
        CosmeticChanger : Destroy( );
    end );
end


getgenv().eteritum =  {
	silent_aim = {
		enable = false,
		manipulation = false,
		closest_part = false,
		show_fov = false,
		show_outline = false,
		show_fill = false,
		action_target_part = false,
		target_parts_ground = {},
		target_parts_air = {},
		hit_part = 'Head',
		fov_radius = 180,
		fov_lerp = 1,
		fov_follow = {},
		fov_color = Color3.fromRGB(120, 81, 166),
		fov_color2 = Color3.fromRGB(255, 255, 255),
		fov_color3 = Color3.fromRGB(120, 81, 166),
		fov_fill_color = Color3.fromRGB(120, 81, 166),
		fov_fill_color2 = Color3.fromRGB(255, 255, 255),
		fov_fill_color3 = Color3.fromRGB(120, 81, 166),
		fov_fill_transparency = 0.6,
		fov_outline_transparency = 0.2,
		fov_outline_color = Color3.fromRGB(0, 0, 0),
		fov_outline_color2 = Color3.fromRGB(0, 0, 0),
		fov_outline_color3 = Color3.fromRGB(0, 0, 0),
		fov_thickness = 1,
		fov_rotation_speed = 90,
		hit_chance = 100,
		checks = {}
	},
	aimbot = {
		enable = false,
		action_target_part = false,
		target_parts_ground = {},
		target_parts_air = {},
		show_fov = false,
		show_outline = false,
		show_fill = false,
		hit_part = 'Head',
		fov_radius = 180,
		fov_lerp = 1,
		fov_follow = {},
		fov_color = Color3.fromRGB(120, 81, 166),
		fov_color2 = Color3.fromRGB(255, 255, 255),
		fov_color3 = Color3.fromRGB(120, 81, 166),
		fov_fill_color = Color3.fromRGB(120, 81, 166),
		fov_fill_color2 = Color3.fromRGB(255, 255, 255),
		fov_fill_color3 = Color3.fromRGB(120, 81, 166),
		fov_fill_transparency = 0.6,
		fov_outline_transparency = 0.2,
		fov_outline_color = Color3.fromRGB(0, 0, 0),
		fov_outline_color2 = Color3.fromRGB(0, 0, 0),
		fov_outline_color3 = Color3.fromRGB(0, 0, 0),
		fov_thickness = 1,
		fov_rotation_speed = 90,
		smoothing = 1,
		on_scope = '',
		reaction_time = 0,
		checks = {}
	},
    auto_loadout = {
        enable = false,
        loadout = {
            'Assault Rifle', 'Handgun', 'Fists', 'Grenade'
        }
    },

    	target_hud = {
		enabled = false,
		method = 'Aimbot'
	},
    knife = {
        always_backstab = false,
    },
    grab_drops = {
        enabled = false;
    },
    auto_respawn = {
        enabled = false,
        delay = 0,
    },
    anti_tripmine = {
        enable = false,
        trigger = {},
        target_distance = false,
        distance = 13,
    },
third_person = {
    enable = false,
    aim_type = "",
    unlock_mouse = false,
    x = 3,
    y = 1.5,
    z = 7.5,
},
aspect_ratio = {
    enable = false,
    x = 1,
    y = 1,
},
anti_aim = {
    enable = false,
    pitch_mode = "down",
    pitch_offset = 0,
    pitch_angle = 0,
    yaw_mode = "jitter",
    yaw_angle = 180,
},
player_status = {
    enabled = false,
    selected = "",
},
verifed_badge = {
    enable = false,
},
    removal = {
        ingame_damage_numbers = false,
        remove_hurt_effect = false,
        no_freeze = false,
        remove_smoke = false, 
        remove_flash = false,
        remove_molotov = false,
        remove_burn_effect = false,
    },
	triggerbot = {
		enable = false,
		team_check = false,
		reaction_time = 0.05,
		shoot_delay = 0.1,
		disable_on_reload = false,
		disable_on_scope = false,
		checks = {},
		whitelist_part = {}
	},
    swap_weapon = {
        enabled = false,
        swapmeleewhennoammo = false,
    },
    auto_ban_weapons = {
        enable = false,
        first_ban = '',
        second_ban = ''
    },
    auto_ban_map = {
        enable = false,
        ban_map = ''
    },
	world = {
		modulation = {
			ambient = { Enabled = false, Value = Color3.fromRGB(255, 255, 255) },
			brightness = { Enabled = false, Value = 1 },
			clocktime = { Enabled = false, Value = 12 },
			colorshift_bottom = { Enabled = false, Value = Color3.fromRGB(255, 255, 255) },
			colorshift_top = { Enabled = false, Value = Color3.fromRGB(255, 255, 255) },
			environmentdiffusescale = { Enabled = false, Value = 1 },
			environmentspecularscale = { Enabled = false, Value = 1 },
			exposurecompensation = { Enabled = false, Value = 1 },
			fogcolor = { Enabled = false, Value = Color3.fromRGB(255, 255, 255) },
			fogend = { Enabled = false, Value = 150 },
			fogstart = { Enabled = false, Value = 20 },
			globalshadows = { Enabled = false, Value = true },
			outdoorambient = { Enabled = false, Value = Color3.fromRGB(255, 255, 255) },
			shadowsoftness = { Enabled = false, Value = 1 },
			technology = { Enabled = false, Value = Enum.Technology.Future }
		},
		effects = {
			bloom = { Enabled = false, Value = { Intensity = 0, Size = 24, Threshold = 0.5 } },
			blur = { Enabled = false, Value = { Size = 24 } },
			colorcorrection = { Enabled = false, Value = { Brightness = 0, Contrast = 0, Saturation = 0, TintColor = Color3.fromRGB(255, 255, 255) } },
			depthoffield = { Enabled = false, Value = { FocusDistance = 0, InFocusRadius = 24, FarIntensity = 1, NearIntensity = 1 } },
			sunrays = { Enabled = false, Value = { Intensity = 1 } }
		},
		weather = {
			enable = false,
			selected = { 'Snow' },
			rate = 200,
			speed = 5,
			size = 1,
			color = Color3.fromRGB(255, 255, 255)
		},
		skybox = {
			enabled = false,
			selected = 'Deep Space'
		},
		atmosphere = {
			enabled = false,
			density = 0.395,
			offset = 0.25,
			glare = 0,
			haze = 0,
			color = Color3.fromRGB(199, 170, 107),
			decay = Color3.fromRGB(106, 112, 125)
		}
	},
	disable_animations = {
		enable = false,
		selected = {}
	},
	custom_hiteffects = {
		enable = false,
		selected = { 'Blood' },
		color = Color3.fromRGB(255, 0, 0),
		clone = {
			enable = false,
			material = 'Neon',
			transparency = 0.5,
			lifetime = 0.8,
			only_last = false
		}
	},

	bullet_tracers = {
		enabled = false,
		color_start = Color3.fromRGB(255, 255, 255),
		color_end = Color3.fromRGB(255, 255, 255),
		texture = 'beam',
		position_lerp = 0,
		lifetime = 1,
		width0 = 0.4,
		width1 = 0.2,
		animation_speed = 2,
		glow = 1
	},
	custom_tracers = {
		enable = false,
		custom_color = Color3.fromRGB(255, 0, 255),
		only_local = false,
		only_enemy = false,
	},
	hit_notify = {
		enabled = false,
		message = '命中 {target} | {damage} | {hitpart}',
		duration = 3,
		anchor = 'Bottom'
	},
	aura = {
		enabled = false,
		selected = 'angel',
		color = Color3.fromRGB(255, 255, 255)
	},
	character = {
		fly = { enabled = false, speed = 100 },
		noclip = false,
		spinbot = { enabled = false, speed = 10 },
		walkspeed_multiplier = { enabled = false, speed = 30 },
		jumppower_multiplier = { enabled = false, speed = 30 },
		infinite_jump = false,
		animation_player = {
			enabled = false,
			selected = 'Custom',
			custom = '',
			speed = 1,
			start_position = 0,
			end_position = 100,
			presets = {
				['Ninjago'] = '96579993895076',
				['Portal Orbit'] = '133811691098518',
				['Spider Orbit'] = '73208745607037',
				['Earth Orbit'] = '137869087140582',
				['Floss'] = '72174079036035',
				['Orange Kid'] = '110064349530772',
				['Egirl'] = '131879764029003',
				['Rock And Roll'] = '120819498172771',
				['Crab'] = '105670906411750',
				['Fortnite Dance'] = '80055417516516',
				['Panda Style'] = '104142334418357',
				['Microphone'] = '125783279336153',
				['Spider Shit'] = '74716792202343',
				['Take Me Back'] = '120605439830304',
				['SuperMan'] = '5104377791',
				['Russia'] = '97018742057666',
				['Zesty Sturd'] = '75949307516001',
				['Laugh It Up'] = '88524886385664',
				['Milky Aura'] = '132430174690239',
				['Du Bist Gut Genug'] = '130249496511744',
				['67'] = '88364071867329',
				['Eagle'] = '129519730893223',
				['Blue Sturdy'] = '84793746467178',
				['Jamal'] = '131086670591743',
				['TikiTiki'] = '74036476248166',
				['Haskell'] = '70489497426313',
				['Minecraft'] = '110111140556704',
				['SpiderMan'] = '78124216949080',
				['Ekitten'] = '124539287210423'
			},
			presets_list = { 'Custom', 'Microphone', 'Spider Orbit', 'Earth Orbit', 'Portal Orbit', 'Panda Style', 'Spider Shit', 'Fortnite Dance', 'Rock And Roll', 'SuperMan', 'Take Me Back', 'Crab', 'Floss', 'Ninjago', 'Egirl', 'Orange Kid', 'Russia', 'Zesty Sturd', 'Laugh It Up', 'Milky Aura', 'Du Bist Gut Genug', '67', 'Eagle', 'Blue Sturdy', 'Jamal', 'TikiTiki', 'Haskell', 'Minecraft', 'SpiderMan', 'Ekitten' }
		},
		sliding = {
			slide_boost = { enabled = false, speed = 100 },
			auto_slide = false
		}
	},
	hitsounds = {
		enable = false,
		remove_default = false,
		volume = 1,
		pitch = 1,
		selected = 'windows xp'
	},
	shootsounds = {
		enable = false,
        volume = 1,
		selected = 'Crossbow'
	},
	kill_notify = {
		enabled = false,
		message = '淘汰 {target}',
		duration = 3
	},
	kill_sound = {
		enabled = false,
		volume = 1,
		selected = 'windows xp'
	},
	device_spoof = {
		enable = false,
		deviceselect = 'MouseKeyboard'
	},
	override_weapon_status = {
		enable = false,
		status = 'Prime'
	},
	rank_spoof = {
		enable = false,
		rank_type = ''
	},
	spoofs = {
		display_name = { enabled = false, value = '' },
		username = { enabled = false, value = '' },
		level = { enabled = false, value = 1 },
		wins = { enabled = false, value = 0 },
		winstreak = { enabled = false, value = 0 },
		fps = { enabled = false, value = '' },
		ping = { enabled = false, value = '' },
		server_region = { enabled = false, value = '' }
	},
	firing = {
		recoil_enabled = false,
		recoil_modifier = 0,
		aim_enabled = false,
		aim_multiplier = 0.20,
		no_spread = false,
        no_impact_markers = false,
		fire_cooldown = false,
		fire_cooldown_delay = 0,
		remove_gun_tracers = false,
		no_muzzle_flash = false,
        full_auto = false,
	},
    reload = {
        faster_reload = false,
    },
	cooldowns = {
		melee_enabled = false,
		melee_modifier = 0,
		dash_enabled = false,
		dash_modifier = 0,
	},
	avatar_spoof = {
		enabled = false,
		user_id = 1
	},
	backpack_spoof = {
		lootbox = 'Weapon Crate',
		count = 999,
		enabled = false,
		individual = false
	},
	ragebot = {
		enabled = false,
		slot = 1,
		anti_knife = false,
		swap_on_empty = false,
		priority_weapon = 'primary',
		attack_mode = 'gun',
		swap_when = 'ammo reserve',
		auto_crouch = false,
		method = 'V2',
		void_spam = false,
		void_spam_hide = 0.20,
		void_spam_attack = 0.40,
		void_spam_settle = 0
	},
	thrower_esp = {
		enable = false,
		name = false,
		name_color = Color3.fromRGB(255, 255, 255),
		name_size = 14,
		distance = false,
		distance_color = Color3.fromRGB(255, 255, 255),
		distance_size = 14,
		image = false,
		thrower_select = {},
		font = 'ProggyTiny'
	},
}


local Config = getgenv().eteritum


local CoreGui = cloneref(game:GetService('CoreGui'))
local Players = cloneref(game:GetService('Players'))
local UserInput = cloneref(game:GetService('UserInputService'))
local RunService = cloneref(game:GetService('RunService'))
local TweenService = cloneref(game:GetService('TweenService'))
local HttpService = cloneref(game:GetService('HttpService'))
local TextService = cloneref(game:GetService('TextService'))
local GuiService = cloneref(game:GetService('GuiService'))




do
local services = setmetatable({}, {
    __index = function(_, service)
        return cloneref(game:GetService(service));
    end;
});

local players = services.Players;
local run_service = services.RunService;
local replicated_storage = services.ReplicatedStorage;

local environment = getgenv();

if environment.boundingboxespcleanup then
    pcall(environment.boundingboxespcleanup);
end;

local local_player = players.LocalPlayer;
local player_gui = local_player:WaitForChild('PlayerGui');
local current_camera = workspace.CurrentCamera;

pcall(run_service.UnbindFromRenderStep, run_service, 'BoundingBoxESP');

local stale_gui = player_gui:FindFirstChild('BoundingBoxESP');

while stale_gui do
    stale_gui:Destroy();
    stale_gui = player_gui:FindFirstChild('BoundingBoxESP');
end;

local fighter_controller = require(local_player:FindFirstChild('FighterController', true));
local item_library = require(replicated_storage.Modules.ItemLibrary);

local vote_remote = ReplicatedStorage.Remotes.Duels:FindFirstChild('Vote')


local screen_gui = Instance.new('ScreenGui');
screen_gui.Name = 'BoundingBoxESP';
screen_gui.ResetOnSpawn = false;
screen_gui.IgnoreGuiInset = true;
screen_gui.DisplayOrder = 10;
screen_gui.Parent = player_gui;

local config = {
    ['colors'] = {
        ['white'] = Color3.new(1, 1, 1);
        ['black'] = Color3.new(0, 0, 0);
        ['accent'] = Color3.fromRGB(110, 140, 255);
        ['dark'] = Color3.fromRGB(22, 28, 54);
        ['shimmer'] = Color3.fromRGB(120, 145, 255);
    };
    ['font'] = {
        ['enum'] = nil;
        ['name'] = 'ProggyClean';
        ['url'] = '';
        ['weight'] = Enum.FontWeight.Regular;
        ['style'] = Enum.FontStyle.Normal;
    };
    ['box'] = {
        ['fill_transparency'] = 0.7;
        ['fill_rotation'] = 90;
        ['spin_speed'] = 240;
        ['shimmer_width'] = 0.7;
        ['cull_distance_sq'] = 6250000;
    };
    ['name'] = {
        ['use_display_name'] = false;
        ['gradient_rotation'] = 0;
    };
    ['health'] = {
        ['show_text'] = true;
        ['text_use_bar_color'] = true;
        ['text_stroke_thickness'] = 0.5;
        ['text_stroke_transparency'] = 0;
        ['bar_width'] = 2;
        ['bar_gap'] = 4;
        ['bar_gap_scale'] = 0.03;
        ['bar_gap_min'] = 3;
        ['bar_background_transparency'] = 0;
        ['shimmer_dim'] = 0.55;
        ['bar_bands'] = 1;
        ['bar_speed'] = -0.6;
        ['text_bands'] = 1;
        ['text_speed'] = 0.5;
    };
    ['info'] = {
        ['enabled'] = true;
        ['gap'] = 5;
        ['gap_scale'] = 0.03;
        ['gap_min'] = 3;
        ['poll_interval'] = 0.1;
        ['no_weapon'] = '[None]';
        ['reload_frames'] = {
            'Reloading';
            'Reloading.';
            'Reloading..';
            'Reloading...';
        };
        ['dots_speed'] = 3;
        ['reload_animations'] = {
            'EmptyReload';
            'EmptyReloadStart';
            'Reload';
        };
        ['icon_enabled'] = false;
        ['icon_scale'] = 0.5;
        ['icon_max_height'] = 110;
        ['icon_width_multiplier'] = 2;
        ['icon_gap'] = 0;
        ['icon_transparency'] = 0;
    };
};

config['colors']['mid'] = config['colors']['white']:Lerp(config['colors']['accent'], 0.5);

config['health']['text_color'] = config['colors']['white'];
config['health']['bar_background_color'] = config['colors']['dark'];
config['health']['high_color'] = config['colors']['accent'];
config['health']['mid_color'] = config['colors']['mid'];
config['health']['low_color'] = config['colors']['white'];
config['health']['text_size'] = 9;

config['info']['name_color'] = config['colors']['white'];
config['info']['ammo_color'] = config['colors']['accent'];
config['info']['reload_color'] = config['colors']['mid'];
config['info']['icon_color'] = config['colors']['accent'];
config['info']['text_size'] = 9;

local variables = {
    ['entities'] = {};
    ['connections'] = {};
    ['icon_cache'] = {};
    ['error_count'] = 0;
    ['corners'] = {
        Vector3.new(-1, -1, -1);
        Vector3.new(-1, -1, 1);
        Vector3.new(-1, 1, -1);
        Vector3.new(-1, 1, 1);
        Vector3.new(1, -1, -1);
        Vector3.new(1, -1, 1);
        Vector3.new(1, 1, -1);
        Vector3.new(1, 1, 1);
    };
    ['limb_names'] = {
        ['Head'] = true;
        ['UpperTorso'] = true;
        ['LowerTorso'] = true;
        ['LeftUpperArm'] = true;
        ['LeftLowerArm'] = true;
        ['LeftHand'] = true;
        ['RightUpperArm'] = true;
        ['RightLowerArm'] = true;
        ['RightHand'] = true;
        ['LeftUpperLeg'] = true;
        ['LeftLowerLeg'] = true;
        ['LeftFoot'] = true;
        ['RightUpperLeg'] = true;
        ['RightLowerLeg'] = true;
        ['RightFoot'] = true;
        ['Torso'] = true;
        ['Left Arm'] = true;
        ['Right Arm'] = true;
        ['Left Leg'] = true;
        ['Right Leg'] = true;
    };
};

local funcs = {};

funcs.helpers = {};

function funcs.helpers:create_wave_sequence(start_color, end_color, bands)
    local points_per_band = math.floor(19 / bands);
    local total_points = points_per_band * bands;
    local points = table.create(total_points + 1);

    for index = 0, total_points do
        local alpha = index / total_points;
        local wave = 0.5 - 0.5 * math.cos(alpha * bands * math.pi * 2);

        points[index + 1] = ColorSequenceKeypoint.new(alpha, start_color:Lerp(end_color, wave));
    end;

    return ColorSequence.new(points);
end;

function funcs.helpers:create_stroke_sequence(base_color, bolt_color, base_color2, bolt_color2)
    local steps = 16;
    local half_width = config['box']['shimmer_width'] * 0.5;
    local points = table.create(steps + 1);

    for index = 0, steps do
        local alpha = index / steps;
        local width = math.clamp(1 - math.abs(alpha - 0.5) / half_width, 0, 1);
        local smooth = width * width * (3 - 2 * width);
        local base = base_color2 and base_color:Lerp(base_color2, alpha) or base_color;
        local bolt = bolt_color2 and bolt_color:Lerp(bolt_color2, alpha) or bolt_color;

        points[index + 1] = ColorSequenceKeypoint.new(alpha, base:Lerp(bolt, smooth));
    end;

    return ColorSequence.new(points);
end;

function funcs.helpers:get_health_color(ratio)
    local health_color = funcs.settings:get('health_color');
    local mid_color = Color3.new(1, 1, 1):Lerp(health_color, 0.5);

    if ratio < 0.5 then
        return config['health']['low_color']:Lerp(mid_color, ratio * 2);
    end;

    return mid_color:Lerp(health_color, (ratio - 0.5) * 2);
end;

function funcs.helpers:create_fill_sequence(fill_color, fill_color2)
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, fill_color2 or Color3.new(1, 1, 1));
        ColorSequenceKeypoint.new(1, fill_color);
    });
end;

funcs.font = {};

function funcs.font:from_custom_asset(path)
    local success, font = pcall(function()
        return Font.new(getcustomasset(path));
    end);

    if success and font then
        return font;
    end;

    return nil;
end;

function funcs.font:from_download()
    local asset_folder = 'BoundingBoxESP';
    local font_name = config['font']['name'];
    local font_url = config['font']['url'];
    local extension = font_url:match('%.([%a%d]+)$') or 'ttf';
    local json_path = asset_folder .. '/' .. font_name .. '.json';
    local font_path = asset_folder .. '/' .. font_name .. '.' .. extension;

    if makefolder and isfolder and not isfolder(asset_folder) then
        pcall(makefolder, asset_folder);
    end;

    if isfile(json_path) then
        local cached_font = funcs.font:from_custom_asset(json_path);

        if cached_font then
            return cached_font;
        end;
    end;

    if not isfile(font_path) then
        local success, font_data = pcall(function()
            return game:HttpGet(font_url);
        end);

        if success and font_data then
            pcall(writefile, font_path, font_data);
        end;
    end;

    if isfile(font_path) then
        local written = pcall(function()
            writefile(json_path, http_service:JSONEncode({
                name = font_name;
                faces = {{
                    name = 'Regular';
                    weight = config['font']['weight'];
                    style = config['font']['style'];
                    assetId = getcustomasset(font_path);
                }};
            }));
        end);

        if written then
            return funcs.font:from_custom_asset(json_path);
        end;
    end;

    return nil;
end;

function funcs.font:load()
    if config['font']['url'] ~= '' and getcustomasset and writefile and isfile then
        local downloaded_font = funcs.font:from_download();

        if downloaded_font then
            return downloaded_font;
        end;
    end;

    if config['font']['enum'] then
        return Font.fromEnum(config['font']['enum']);
    end;

    return Font.fromName(config['font']['name'], config['font']['weight'], config['font']['style']);
end;

funcs.box = {};

function funcs.box:make_frame(parent, color, position, size)
    local frame = Instance.new('Frame');
    frame.BackgroundTransparency = 1;
    frame.BorderSizePixel = 0;
    frame.Position = position;
    frame.Size = size;

    local stroke = Instance.new('UIStroke');
    stroke.Color = color;
    stroke.Thickness = 1;
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border;
    stroke.Parent = frame;

    frame.Parent = parent;

    return frame, stroke;
end;

function funcs.box:make_info_label(parent, order, color, text)
    local label = Instance.new('TextLabel');
    label.BackgroundTransparency = 1;
    label.BorderSizePixel = 0;
    label.FontFace = variables['font'];
    label.LayoutOrder = order;
    label.Size = UDim2.fromOffset(128, 12);
    label.Text = text;
    label.TextColor3 = color;
    label.TextScaled = false;
    label.TextSize = 9;
    label.TextStrokeTransparency = 0;
    label.TextStrokeColor3 = Color3.new(0, 0, 0);
    label.TextTruncate = Enum.TextTruncate.AtEnd;
    label.TextWrapped = false;
    label.TextXAlignment = Enum.TextXAlignment.Left;

    local grad = Instance.new('UIGradient');
    grad.Enabled = false;
    grad.Parent = label;

    label.Parent = parent;

    return label;
end;

function funcs.box:create(name_text)
    local colors = config['colors'];

    local box, box_stroke = funcs.box:make_frame(screen_gui, colors['white'], UDim2.new(), UDim2.new());
    box.BackgroundColor3 = colors['white'];
    box.BackgroundTransparency = config['box']['fill_transparency'];
    box.Visible = false;

    local fill_gradient = Instance.new('UIGradient');
    fill_gradient.Color = variables['fill_sequence'];
    fill_gradient.Rotation = config['box']['fill_rotation'];
    fill_gradient.Parent = box;

    local spin_gradient = Instance.new('UIGradient');
    spin_gradient.Color = variables['stroke_shimmer'];
    spin_gradient.Parent = box_stroke;

    local border_outer, border_outer_stroke = funcs.box:make_frame(box, colors['black'], UDim2.fromOffset(-1, -1), UDim2.new(1, 2, 1, 2));
    local border_inner, border_inner_stroke = funcs.box:make_frame(box, colors['black'], UDim2.fromOffset(1, 1), UDim2.new(1, -2, 1, -2));

    local name_label = Instance.new('TextLabel');
    name_label.AnchorPoint = Vector2.new(0.5, 1);
    name_label.BackgroundTransparency = 1;
    name_label.BorderSizePixel = 0;
    name_label.FontFace = variables['font'];
    name_label.Position = UDim2.new(0.5, 0, 0, -4);
    name_label.Size = UDim2.fromOffset(128, 12);
    name_label.Text = name_text;
    name_label.TextColor3 = funcs.settings:get('name_color');
    name_label.TextScaled = false;
    name_label.TextSize = 9;
    name_label.TextStrokeTransparency = 0;
    name_label.TextStrokeColor3 = Color3.new(0, 0, 0);
    name_label.TextTruncate = Enum.TextTruncate.AtEnd;
    name_label.TextWrapped = false;

    local name_gradient = Instance.new('UIGradient');
    name_gradient.Color = variables['name_gradient'];
    name_gradient.Rotation = config['name']['gradient_rotation'];
    name_gradient.Parent = name_label;

    name_label.Parent = box;

    local bar_outer = Instance.new('Frame');
    bar_outer.AnchorPoint = Vector2.new(1, 0);
    bar_outer.BackgroundColor3 = colors['black'];
    bar_outer.BorderSizePixel = 0;
    bar_outer.Position = UDim2.new(0, -config['health']['bar_gap'], 0, -2);
    bar_outer.Size = UDim2.new(0, config['health']['bar_width'] + 2, 1, 4);
    bar_outer.Parent = box;

    local bar_inner = Instance.new('Frame');
    bar_inner.BackgroundColor3 = config['health']['bar_background_color'];
    bar_inner.BackgroundTransparency = config['health']['bar_background_transparency'];
    bar_inner.BorderSizePixel = 0;
    bar_inner.Position = UDim2.fromOffset(1, 1);
    bar_inner.Size = UDim2.new(1, -2, 1, -2);
    bar_inner.Parent = bar_outer;

    local health_fill = Instance.new('Frame');
    health_fill.AnchorPoint = Vector2.new(0, 1);
    health_fill.BackgroundColor3 = config['health']['high_color'];
    health_fill.BorderSizePixel = 0;
    health_fill.Position = UDim2.fromScale(0, 1);
    health_fill.Size = UDim2.fromScale(1, 1);
    health_fill.Parent = bar_inner;

    local bar_gradient = Instance.new('UIGradient');
    bar_gradient.Color = variables['bar_shimmer'];
    bar_gradient.Rotation = 90;
    bar_gradient.Parent = health_fill;

    local health_label;
    local health_text_gradient;

    if config['health']['show_text'] then
        health_label = Instance.new('TextLabel');
        health_label.AnchorPoint = Vector2.new(1, 0.1);
        health_label.BackgroundTransparency = 1;
        health_label.BorderSizePixel = 0;
        health_label.FontFace = variables['font'];
        health_label.Position = UDim2.new(0, -3, 1, 0);
        health_label.Size = UDim2.fromOffset(48, 12);
        health_label.Text = '';
        health_label.TextColor3 = config['health']['text_use_bar_color'] and config['health']['high_color'] or config['health']['text_color'];
        health_label.TextScaled = false;
        health_label.TextSize = 9;
        health_label.TextStrokeTransparency = 0;
        health_label.TextStrokeColor3 = Color3.new(0, 0, 0);
        health_label.TextTruncate = Enum.TextTruncate.AtEnd;
        health_label.TextWrapped = false;
        health_label.TextXAlignment = Enum.TextXAlignment.Right;

        health_text_gradient = Instance.new('UIGradient');
        health_text_gradient.Color = variables['text_shimmer'];
        health_text_gradient.Parent = health_label;

        health_label.Parent = bar_inner;
    end;

    local info_name;
    local info_ammo;
    local info_reload;
    local info_frame;
    local info_name_gradient;
    local info_ammo_gradient;
    local info_reload_gradient;

    if config['info']['enabled'] then
        info_frame = Instance.new('Frame');
        info_frame.BackgroundTransparency = 1;
        info_frame.BorderSizePixel = 0;
        info_frame.Position = UDim2.new(1, config['info']['gap'], 0, 0);
        info_frame.Size = UDim2.fromOffset(128, config['info']['text_size'] * 3 + 2);

        local list_layout = Instance.new('UIListLayout');
        list_layout.Padding = UDim.new(0, 1);
        list_layout.SortOrder = Enum.SortOrder.LayoutOrder;
        list_layout.Parent = info_frame;

        info_name = funcs.box:make_info_label(info_frame, 1, funcs.settings:get('weapon_name_color'), config['info']['no_weapon']);
        info_ammo = funcs.box:make_info_label(info_frame, 2, funcs.settings:get('weapon_ammo_color'), '');
        info_ammo.Visible = false;

        info_reload = funcs.box:make_info_label(info_frame, 3, funcs.settings:get('weapon_reload_color'), config['info']['reload_frames'][1]);
        info_reload.Visible = false;

        info_name_gradient = Instance.new('UIGradient');
        info_name_gradient.Color = variables['weapon_name_sequence'];
        info_name_gradient.Enabled = false;
        info_name_gradient.Parent = info_name;

        info_ammo_gradient = Instance.new('UIGradient');
        info_ammo_gradient.Color = variables['weapon_ammo_sequence'];
        info_ammo_gradient.Enabled = false;
        info_ammo_gradient.Parent = info_ammo;

        info_reload_gradient = Instance.new('UIGradient');
        info_reload_gradient.Color = variables['weapon_reload_sequence'];
        info_reload_gradient.Enabled = false;
        info_reload_gradient.Parent = info_reload;

        info_frame.Parent = box;
    end;

    return {
        ['box'] = box;
        ['box_stroke'] = box_stroke;
        ['fill_gradient'] = fill_gradient;
        ['border_strokes'] = {
            border_outer_stroke;
            border_inner_stroke;
        };
        ['name_label'] = name_label;
        ['bar_outer'] = bar_outer;
        ['info_frame'] = info_frame;
        ['spin_gradient'] = spin_gradient;
        ['name_gradient'] = name_gradient;
        ['health_fill'] = health_fill;
        ['bar_gradient'] = bar_gradient;
        ['health_label'] = health_label;
        ['health_text_gradient'] = health_text_gradient;
        ['info_name'] = info_name;
        ['info_ammo'] = info_ammo;
        ['info_reload'] = info_reload;
        ['info_name_gradient'] = info_name_gradient;
        ['info_ammo_gradient'] = info_ammo_gradient;
        ['info_reload_gradient'] = info_reload_gradient;
        ['want_ammo'] = false;
        ['want_reload'] = false;
    };
end;

funcs.weapon = {};

function funcs.weapon:get_info(player)
    if not fighter_controller then
        return nil;
    end;

    local fighter = fighter_controller:GetFighter(player);
    local equipped_item = fighter and fighter.EquippedItem;

    if not equipped_item then
        return nil;
    end;

    local view_model = equipped_item.ViewModel;
    local reloading = false;

    if view_model then
        for _, animation_name in next, config['info']['reload_animations'] do
            if view_model:IsAnimationPlaying(animation_name) then
                reloading = true;
                break;
            end;
        end;
    end;

    local success, ammo = pcall(equipped_item.Get, equipped_item, 'Ammo');

    if not success then
        ammo = nil;
    end;

    local item_info = equipped_item.Info;
    local max_ammo = item_info and item_info.MaxAmmo;

    return tostring(equipped_item.Name), ammo, max_ammo, reloading;
end;

function funcs.weapon:get_icon(weapon_name)
    local cached_icon = variables['icon_cache'][weapon_name];

    if cached_icon ~= nil then
        return cached_icon or nil;
    end;

    local icon = false;

    if item_library then
        local success, result = pcall(function()
            local view_models = item_library.ViewModels;
            local view_model_data = view_models and view_models[weapon_name];

            return view_model_data and view_model_data.EliminationFeedImage;
        end);

        if success and result then
            if type(result) == 'number' then
                icon = 'rbxassetid://' .. result;
            elseif type(result) == 'string' and result ~= '' then
                icon = result;
            end;
        end;
    end;

    variables['icon_cache'][weapon_name] = icon;

    return icon or nil;
end;

funcs.info = {};

function funcs.info:apply(entity, weapon_name, ammo, max_ammo, reloading)
    local name_label = entity.info_name;
    local ammo_label = entity.info_ammo;
    local reload_label = entity.info_reload;
    local icon = entity.icon;

    if weapon_name == nil then
        if entity.shown_name ~= config['info']['no_weapon'] then
            entity.shown_name = config['info']['no_weapon'];
            name_label.Text = config['info']['no_weapon'];
            ammo_label.Visible = false;
            entity.want_ammo = false;
            reload_label.Visible = false;
            entity.want_reload = false;
            entity.shown_ammo = nil;
            entity.shown_max = nil;
            entity.shown_reloading = false;

            if icon then
                icon.Visible = false;
                entity.want_icon = false;
            end;
        end;

        return;
    end;

    if entity.shown_name ~= weapon_name then
        entity.shown_name = weapon_name;
        name_label.Text = weapon_name;

        if icon then
            local icon_image = funcs.weapon:get_icon(weapon_name);

            if icon_image then
                icon.Image = icon_image;
                icon.Visible = true;
                entity.want_icon = true;
            else
                icon.Visible = false;
                entity.want_icon = false;
            end;
        end;
    end;

    if ammo == nil and max_ammo == nil then
        ammo_label.Visible = false;
            entity.want_ammo = false;
        entity.shown_ammo = nil;
        entity.shown_max = nil;
    elseif not ammo_label.Visible or entity.shown_ammo ~= ammo or entity.shown_max ~= max_ammo then
        entity.shown_ammo = ammo;
        entity.shown_max = max_ammo;
        ammo_label.Text = (ammo ~= nil and tostring(ammo) or '?') .. '/' .. (max_ammo ~= nil and tostring(max_ammo) or '?');
        ammo_label.Visible = true;
        entity.want_ammo = true;
    end;

    if reloading ~= entity.shown_reloading then
        entity.shown_reloading = reloading;
        reload_label.Visible = reloading;
        entity.want_reload = reloading;
        entity.dot_index = 0;
    end;
end;

funcs.entity = {};

function funcs.entity:track(player)
    if player == local_player or variables['entities'][player] then
        return;
    end;

    local entity = funcs.box:create(config['name']['use_display_name'] and player.DisplayName or player.Name);

    entity.player = player;
    entity.character = nil;
    entity.cached_character = nil;
    entity.last_child_count = -1;
    entity.next_rescan = 0;
    entity.parts = {};
    entity.root_part = nil;
    entity.last_health_changed = true;
    entity.smooth_x = 0;
    entity.smooth_y = 0;
    entity.smooth_w = 0;
    entity.smooth_h = 0;
    entity.drawing = false;
    entity.humanoid = nil;
    entity.last_health = -1;
    entity.last_max = -1;
    entity.next_poll = 0;
    entity.shown_name = nil;
    entity.shown_ammo = nil;
    entity.shown_max = nil;
    entity.shown_reloading = false;
    entity.dot_index = 0;
    entity.text_size = 0;
    entity.bar_gap = config['health']['bar_gap'];
    entity.info_gap = config['info']['gap'];
    entity.connections = {};

    variables['entities'][player] = entity;

    local function on_character_added(character)
        entity.character = nil;
        entity.cached_character = nil;
        entity.last_child_count = -1;
        entity.next_rescan = 0;
        table.clear(entity.parts);
        entity.root_part = nil;
        entity.humanoid = nil;
        entity.last_health = -1;
        entity.drawing = false;

        local root_part = character:WaitForChild('HumanoidRootPart', 10);
        local humanoid = character:FindFirstChildOfClass('Humanoid') or character:WaitForChild('Humanoid', 10);

        if root_part and humanoid and character.Parent and variables['entities'][player] == entity then
            entity.character = character;
            entity.humanoid = humanoid;
            entity.root_part = root_part;
            entity.last_health_changed = true;

            entity.connections[3] = humanoid:GetPropertyChangedSignal('Health'):Connect(function()
                entity.last_health_changed = true;
            end);

            entity.connections[4] = humanoid:GetPropertyChangedSignal('MaxHealth'):Connect(function()
                entity.last_health_changed = true;
            end);
        end;
    end;

    entity.connections[1] = player.CharacterAdded:Connect(on_character_added);

    entity.connections[2] = player.CharacterRemoving:Connect(function()
        entity.character = nil;
        entity.humanoid = nil;
        entity.root_part = nil;
        entity.drawing = false;
        entity.box.Visible = false;
    end);

    if player.Character then
        task.spawn(on_character_added, player.Character);
    end;
end;

function funcs.entity:untrack(player)
    local entity = variables['entities'][player];

    if entity then
        variables['entities'][player] = nil;

        for _, connection in next, entity.connections do
            connection:Disconnect();
        end;

        entity.box:Destroy();
    end;
end;

funcs.core = {};

function funcs.core:update()
    LPH_ATTRIBUTES(VM(NONE))
    local viewport = current_camera.ViewportSize;
    local clock = os.clock();
    local enabled = funcs.settings:get('enabled');
    local box_animate = funcs.settings:get('box_animate');
    local fill_animate = funcs.settings:get('fill_animate');
    local name_animate = funcs.settings:get('name_animate');
    local health_animate = funcs.settings:get('health_animate');

    local rotation = box_animate and (clock * config['box']['spin_speed'] * funcs.settings:get('box_speed') * 2) % 360 or 0;
    local fill_offset = fill_animate and Vector2.new((clock * funcs.settings:get('fill_speed') % 1) * 2 - 1, 0) or Vector2.zero;
    local name_speed = funcs.settings:get('name_speed');
    local name_offset = name_animate and Vector2.new((clock * name_speed % 1) * 2 - 1, 0) or Vector2.zero;
    local health_speed = funcs.settings:get('health_speed');
    local bar_offset = health_animate and Vector2.new(0, (clock * health_speed * -1.2 % 1) * 2 - 1) or Vector2.zero;
    local text_offset = health_animate and Vector2.new((clock * health_speed % 1) * 2 - 1, 0) or Vector2.zero;

    local weapon_icon_animate = funcs.settings:get('weapon_icon_animate');
    local weapon_name_animate = funcs.settings:get('weapon_name_animate');
    local weapon_ammo_animate = funcs.settings:get('weapon_ammo_animate');
    local weapon_reload_animate = funcs.settings:get('weapon_reload_animate');

    local weapon_icon_offset = weapon_icon_animate and Vector2.new((clock * funcs.settings:get('weapon_icon_speed') % 1) * 2 - 1, 0) or Vector2.zero;
    local weapon_name_offset = weapon_name_animate and Vector2.new((clock * funcs.settings:get('weapon_name_speed') % 1) * 2 - 1, 0) or Vector2.zero;
    local weapon_ammo_offset = weapon_ammo_animate and Vector2.new((clock * funcs.settings:get('weapon_ammo_speed') % 1) * 2 - 1, 0) or Vector2.zero;
    local weapon_reload_offset = weapon_reload_animate and Vector2.new((clock * funcs.settings:get('weapon_reload_speed') % 1) * 2 - 1, 0) or Vector2.zero;
    local dot_index = math.floor(clock * config['info']['dots_speed']) % #config['info']['reload_frames'] + 1;
    local enabled_shimmer = funcs.settings:get('shimmer');
    local enabled_box = funcs.settings:get('box');
    local enabled_fill = funcs.settings:get('fill');
    local enabled_name = funcs.settings:get('name');
    local enabled_health = funcs.settings:get('health_bar');
    local enabled_weapon_icon = funcs.settings:get('weapon_icon');
    local enabled_weapon_name = funcs.settings:get('weapon_name');
    local enabled_weapon_ammo = funcs.settings:get('weapon_ammo');
    local enabled_weapon_reload = funcs.settings:get('weapon_reload');
    local enabled_weapon = (enabled_weapon_name or enabled_weapon_ammo or enabled_weapon_reload) and config['info']['enabled'];
    local anything_on = enabled_shimmer or enabled_box or enabled_fill or enabled_name or enabled_health or enabled_weapon;

    local box_color = funcs.settings:get('box_color');
    local shimmer_color = funcs.settings:get('shimmer_color');
    local fill_color = funcs.settings:get('fill_color');
    local name_color = funcs.settings:get('name_color');
    local health_color = funcs.settings:get('health_color');
    local weapon_color = funcs.settings:get('weapon_color');

    local box_color2 = funcs.settings:get('box_color2');
    local shimmer_color2 = funcs.settings:get('shimmer_color2');
    local fill_color2 = funcs.settings:get('fill_color2');
    local name_color2 = funcs.settings:get('name_color2');
    local health_color2 = funcs.settings:get('health_color2');

    local weapon_key = tostring(funcs.settings:get('weapon_icon_color'))
        .. tostring(funcs.settings:get('weapon_icon_color2'))
        .. tostring(funcs.settings:get('weapon_name_color'))
        .. tostring(funcs.settings:get('weapon_name_color2'))
        .. tostring(funcs.settings:get('weapon_ammo_color'))
        .. tostring(funcs.settings:get('weapon_ammo_color2'))
        .. tostring(funcs.settings:get('weapon_reload_color'))
        .. tostring(funcs.settings:get('weapon_reload_color2'));

    weapon_key = weapon_key
        .. funcs.settings:get('box_transparency')
        .. '/' .. funcs.settings:get('fill_transparency')
        .. '/' .. funcs.settings:get('name_transparency')
        .. '/' .. funcs.settings:get('health_transparency')
        .. '/' .. funcs.settings:get('shimmer_transparency')
        .. '/' .. funcs.settings:get('weapon_icon_transparency')
        .. '/' .. funcs.settings:get('weapon_name_transparency')
        .. '/' .. funcs.settings:get('weapon_ammo_transparency')
        .. '/' .. funcs.settings:get('weapon_reload_transparency');

    if weapon_key ~= variables['last_weapon_key'] then
        variables['last_weapon_key'] = weapon_key;
        variables['last_box_color'] = nil;
    end;

    if box_color ~= variables['last_box_color']
        or shimmer_color ~= variables['last_shimmer_color']
        or fill_color ~= variables['last_fill_color']
        or name_color ~= variables['last_name_color']
        or health_color ~= variables['last_health_color']
        or weapon_color ~= variables['last_weapon_color']
        or box_color2 ~= variables['last_box_color2']
        or shimmer_color2 ~= variables['last_shimmer_color2']
        or fill_color2 ~= variables['last_fill_color2']
        or name_color2 ~= variables['last_name_color2']
        or health_color2 ~= variables['last_health_color2'] then
        variables['last_box_color'] = box_color;
        variables['last_shimmer_color'] = shimmer_color;
        variables['last_fill_color'] = fill_color;
        variables['last_name_color'] = name_color;
        variables['last_health_color'] = health_color;
        variables['last_weapon_color'] = weapon_color;
        variables['last_box_color2'] = box_color2;
        variables['last_shimmer_color2'] = shimmer_color2;
        variables['last_fill_color2'] = fill_color2;
        variables['last_name_color2'] = name_color2;
        variables['last_health_color2'] = health_color2;

        funcs.settings:refresh_colors();
    end;

    for _, entity in next, variables['entities'] do
        local character = entity.character;
        local box = entity.box;

        if not enabled or not anything_on then
            entity.drawing = false;
            box.Visible = false;
            continue;
        end;

        if character and character.Parent then
            local root_part = entity.root_part or character:FindFirstChild('HumanoidRootPart');
            local visible_to_camera = false;

            if root_part then
                local offset = root_part.Position - current_camera.CFrame.Position;
                local distance_sq = offset.X * offset.X + offset.Y * offset.Y + offset.Z * offset.Z;

                if distance_sq <= config['box']['cull_distance_sq'] then
                    visible_to_camera = offset:Dot(current_camera.CFrame.LookVector) > -root_part.Size.Magnitude;
                end;
            end;

            if not visible_to_camera then
                entity.drawing = false;
                box.Visible = false;
                continue;
            end;

            if clock >= (entity.next_rescan or 0) then
                entity.next_rescan = clock + 0.25;

                local children = character:GetChildren();

                if entity.cached_character ~= character or #children ~= entity.last_child_count then
                    entity.cached_character = character;
                    entity.last_child_count = #children;

                    table.clear(entity.parts);

                    local limb_names = variables['limb_names'];

                    for _, child in next, children do
                        if child:IsA('BasePart') and limb_names[child.Name] then
                            table.insert(entity.parts, child);
                        end;
                    end;

                    if #entity.parts == 0 then
                        for _, child in next, children do
                            if child:IsA('BasePart') and child.Name ~= 'HumanoidRootPart' then
                                table.insert(entity.parts, child);
                            end;
                        end;
                    end;
                end;
            end;

            local corners = variables['corners'];
            local padding = 2;
            local clamp_margin = 50;
            local reject_offset = viewport * 0.5;
            local clamp_min_x = -clamp_margin;
            local clamp_max_x = viewport.X + clamp_margin;
            local clamp_min_y = -clamp_margin;
            local clamp_max_y = viewport.Y + clamp_margin;
            local reject_min_x = -reject_offset.X;
            local reject_max_x = viewport.X + reject_offset.X;
            local reject_min_y = -reject_offset.Y;
            local reject_max_y = viewport.Y + reject_offset.Y;
            local min_x, min_y = math.huge, math.huge;
            local max_x, max_y = -math.huge, -math.huge;
            local valid = false;

            for part_index = 1, #entity.parts do
                local part = entity.parts[part_index];
                local half_size = part.Size * 0.5;

                if half_size.X ~= 0 or half_size.Y ~= 0 or half_size.Z ~= 0 then
                    local cframe = part.CFrame;

                    for corner_index = 1, 8 do
                        local screen_point = current_camera:WorldToViewportPoint(cframe:PointToWorldSpace(corners[corner_index] * half_size));

                        if screen_point.Z > 0 then
                            local point_x = screen_point.X;
                            local point_y = screen_point.Y;

                            if point_x >= reject_min_x and point_x <= reject_max_x and point_y >= reject_min_y and point_y <= reject_max_y then
                                if point_x < clamp_min_x then
                                    point_x = clamp_min_x;
                                elseif point_x > clamp_max_x then
                                    point_x = clamp_max_x;
                                end;

                                if point_y < clamp_min_y then
                                    point_y = clamp_min_y;
                                elseif point_y > clamp_max_y then
                                    point_y = clamp_max_y;
                                end;

                                valid = true;

                                if point_x - padding < min_x then
                                    min_x = point_x - padding;
                                end;

                                if point_x + padding > max_x then
                                    max_x = point_x + padding;
                                end;

                                if point_y - padding < min_y then
                                    min_y = point_y - padding;
                                end;

                                if point_y + padding > max_y then
                                    max_y = point_y + padding;
                                end;
                            end;
                        end;
                    end;
                end;
            end;

            if valid then
                local view_margin = 100;
                local min_size = 2;

                min_x = math.max(-view_margin, math.min(min_x, viewport.X + view_margin));
                max_x = math.max(min_x + min_size, math.min(max_x, viewport.X + view_margin));
                min_y = math.max(-view_margin, math.min(min_y, viewport.Y + view_margin));
                max_y = math.max(min_y + min_size, math.min(max_y, viewport.Y + view_margin));

                local target_x = math.floor(min_x);
                local target_y = math.floor(min_y);
                local target_w = math.floor(max_x) - target_x;
                local target_h = math.floor(max_y) - target_y;
                local smoothing = 0.25;

                if smoothing > 0 and entity.drawing then
                    local alpha = 1 - smoothing;

                    entity.smooth_x = entity.smooth_x + (target_x - entity.smooth_x) * alpha;
                    entity.smooth_y = entity.smooth_y + (target_y - entity.smooth_y) * alpha;
                    entity.smooth_w = entity.smooth_w + (target_w - entity.smooth_w) * alpha;
                    entity.smooth_h = entity.smooth_h + (target_h - entity.smooth_h) * alpha;
                else
                    entity.smooth_x = target_x;
                    entity.smooth_y = target_y;
                    entity.smooth_w = target_w;
                    entity.smooth_h = target_h;
                end;

                local floor_x = math.floor(entity.smooth_x + 0.5);
                local floor_y = math.floor(entity.smooth_y + 0.5);

                box.Position = UDim2.fromOffset(floor_x, floor_y);
                box.Size = UDim2.fromOffset(math.floor(entity.smooth_w + 0.5), math.floor(entity.smooth_h + 0.5));

                local bar_gap = math.clamp(math.floor(entity.smooth_h * config['health']['bar_gap_scale']), config['health']['bar_gap_min'], config['health']['bar_gap']);

                if bar_gap ~= entity.bar_gap then
                    entity.bar_gap = bar_gap;
                    entity.bar_outer.Position = UDim2.new(0, -bar_gap, 0, -2);

                    local health_label = entity.health_label;

                    if health_label then
                        health_label.Position = UDim2.new(0, -bar_gap, health_label.Position.Y.Scale, 0);
                    end;
                end;

                local info_frame = entity.info_frame;

                if info_frame then
                    local info_gap = math.clamp(math.floor(entity.smooth_h * config['info']['gap_scale']), config['info']['gap_min'], config['info']['gap']);

                    if info_gap ~= entity.info_gap then
                        entity.info_gap = info_gap;
                        info_frame.Position = UDim2.new(1, info_gap, 0, 0);
                    end;
                end;

                local icon = entity.icon;

                if icon and icon.Visible then
                    local icon_height = 32;
                    local icon_width = 64;

                    icon.Size = UDim2.fromOffset(icon_width, icon_height);
                end;

                local text_size = 9;

                if not entity.text_size or entity.text_size ~= text_size then
                    entity.text_size = text_size;

                    local name_label = entity.name_label;

                    name_label.TextSize = text_size;
                    name_label.Size = UDim2.fromOffset(128, text_size + 3);

                    local health_label = entity.health_label;

                    if health_label then
                        health_label.TextSize = text_size;
                        health_label.Size = UDim2.fromOffset(48, text_size + 3);
                    end;

                    if entity.info_name then
                        entity.info_name.TextSize = text_size;
                        entity.info_name.Size = UDim2.fromOffset(128, text_size + 3);
                    end;

                    if entity.info_ammo then
                        entity.info_ammo.TextSize = text_size;
                        entity.info_ammo.Size = UDim2.fromOffset(128, text_size + 3);
                    end;

                    if entity.info_reload then
                        entity.info_reload.TextSize = text_size;
                        entity.info_reload.Size = UDim2.fromOffset(128, text_size + 3);
                    end;
                end;

                if enabled_shimmer and box_animate then
                    entity.spin_gradient.Rotation = rotation;
                end;

                if enabled_name and name_animate then
                    entity.name_gradient.Offset = name_offset;
                end;

                if enabled_fill and fill_animate then
                    entity.fill_gradient.Offset = fill_offset;
                end;

                if enabled_health and health_animate then
                    entity.bar_gradient.Offset = bar_offset;

                    if entity.health_text_gradient then
                        entity.health_text_gradient.Offset = text_offset;
                    end;
                end;

                if entity.icon_gradient and weapon_icon_animate then
                    entity.icon_gradient.Offset = weapon_icon_offset;
                end;

                if entity.info_name_gradient then
                    if weapon_name_animate then
                        entity.info_name_gradient.Offset = weapon_name_offset;
                    end;

                    if weapon_ammo_animate then
                        entity.info_ammo_gradient.Offset = weapon_ammo_offset;
                    end;

                    if weapon_reload_animate then
                        entity.info_reload_gradient.Offset = weapon_reload_offset;
                    end;
                end;

                local humanoid = entity.humanoid;

                if humanoid and humanoid.Parent and entity.last_health_changed then
                    entity.last_health_changed = false;
                    local health = humanoid.Health;
                    local max_health = humanoid.MaxHealth;

                    if health ~= entity.last_health or max_health ~= entity.last_max then
                        entity.last_health = health;
                        entity.last_max = max_health;

                        local ratio = max_health > 0 and math.clamp(health / max_health, 0, 1) or 0;
                        local health_color = funcs.helpers:get_health_color(ratio);

                        entity.health_fill.Size = UDim2.fromScale(1, ratio);
                        entity.health_fill.BackgroundColor3 = health_color;

                        if entity.health_label then
                            entity.health_label.Position = UDim2.new(0, -entity.bar_gap, 1 - ratio, 0);
                            entity.health_label.Text = tostring(math.ceil(health)) .. 'HP';
                            entity.health_label.TextColor3 = config['health']['text_use_bar_color'] and health_color or config['health']['text_color'];
                        end;
                    end;
                end;

                if config['info']['enabled'] then
                    if clock >= entity.next_poll then
                        entity.next_poll = clock + config['info']['poll_interval'];

                        local success, weapon_name, ammo, max_ammo, reloading = pcall(funcs.weapon.get_info, funcs.weapon, entity.player);

                        funcs.info:apply(entity, success and weapon_name or nil, ammo, max_ammo, reloading);
                    end;

                    if entity.shown_reloading and entity.dot_index ~= dot_index then
                        entity.dot_index = dot_index;
                        entity.info_reload.Text = config['info']['reload_frames'][dot_index];
                    end;
                end;

                box.BackgroundTransparency = enabled_fill and funcs.settings:get('fill_transparency') or 1;
                entity.spin_gradient.Enabled = enabled_shimmer;
                entity.box_stroke.Color = enabled_shimmer and entity.box_stroke.Color or box_color;
                entity.name_gradient.Enabled = enabled_shimmer;
                entity.box_stroke.Enabled = enabled_box;
                entity.border_strokes[1].Enabled = enabled_box;
                entity.border_strokes[2].Enabled = enabled_box;
                entity.name_label.Visible = enabled_name;
                entity.bar_outer.Visible = enabled_health;

                if entity.info_frame then
                    entity.info_frame.Visible = enabled_weapon;

                    entity.info_name.Visible = enabled_weapon_name;

                    if entity.info_ammo then
                        entity.info_ammo.Visible = enabled_weapon_ammo and entity.want_ammo;
                    end;

                    if entity.info_reload then
                        entity.info_reload.Visible = enabled_weapon_reload and entity.want_reload;
                    end;

                    if entity.info_name_gradient then
                        entity.info_name_gradient.Enabled = weapon_name_animate;
                        entity.info_ammo_gradient.Enabled = weapon_ammo_animate;
                        entity.info_reload_gradient.Enabled = weapon_reload_animate;
                    end;
                end;

                if entity.icon then
                    entity.icon.Visible = enabled_weapon_icon and entity.want_icon and entity.icon.Image ~= '';

                    if entity.icon_gradient then
                        entity.icon_gradient.Enabled = weapon_icon_animate;
                    end;
                end;

                entity.drawing = true;
                box.Visible = true;
            else
                entity.drawing = false;
                box.Visible = false;
            end;
        else
            entity.drawing = false;
            box.Visible = false;
        end;
    end;
end;

function funcs.core:cleanup()
    environment.boundingboxespcleanup = nil;

    for _, connection in next, variables['connections'] do
        connection:Disconnect();
    end;

    table.clear(variables['connections']);

    environment.boundingboxesp = nil;

    pcall(run_service.UnbindFromRenderStep, run_service, 'BoundingBoxESP');

    for player in next, variables['entities'] do
        funcs.entity:untrack(player);
    end;

    screen_gui:Destroy();
end;

environment.boundingboxespcleanup = funcs.core.cleanup;

local shimmer_dim = config['health']['shimmer_dim'];

funcs.settings = {};

local settings_defaults = {
    ['enabled'] = false;
    ['box'] = false;
    ['fill'] = false;
    ['name'] = false;
    ['health_bar'] = false;
    ['weapon'] = false;
    ['shimmer'] = false;
    ['gradient_speed'] = 0.5;
    ['box_color'] = config['colors']['shimmer'];
    ['shimmer_color'] = Color3.new(1, 1, 1);
    ['fill_color'] = config['colors']['accent'];
    ['name_color'] = config['colors']['white'];
    ['health_color'] = config['colors']['accent'];
    ['weapon_color'] = config['colors']['accent'];

    ['box_color2'] = config['colors']['shimmer'];
    ['shimmer_color2'] = Color3.new(1, 1, 1);
    ['fill_color2'] = Color3.new(1, 1, 1);
    ['name_color2'] = Color3.new(1, 1, 1);
    ['health_color2'] = config['colors']['white'];

    ['box_animate'] = true;
    ['box_speed'] = 0.5;
    ['fill_animate'] = false;
    ['fill_speed'] = 0.5;
    ['name_animate'] = true;
    ['name_speed'] = 0.5;
    ['health_animate'] = true;
    ['health_speed'] = 0.5;

    ['weapon_icon'] = false;
    ['weapon_name'] = false;
    ['weapon_ammo'] = false;
    ['weapon_reload'] = false;

    ['weapon_icon_color'] = config['colors']['accent'];
    ['weapon_icon_color2'] = Color3.new(1, 1, 1);
    ['weapon_name_color'] = config['colors']['white'];
    ['weapon_name_color2'] = Color3.new(1, 1, 1);
    ['weapon_ammo_color'] = config['colors']['accent'];
    ['weapon_ammo_color2'] = Color3.new(1, 1, 1);
    ['weapon_reload_color'] = config['colors']['mid'];
    ['weapon_reload_color2'] = Color3.new(1, 1, 1);

    ['weapon_icon_animate'] = false;
    ['weapon_icon_speed'] = 0.5;
    ['weapon_name_animate'] = false;
    ['weapon_name_speed'] = 0.5;
    ['weapon_ammo_animate'] = false;
    ['weapon_ammo_speed'] = 0.5;
    ['weapon_reload_animate'] = false;
    ['weapon_reload_speed'] = 0.5;

    ['box_transparency'] = 0;
    ['fill_transparency'] = config['box']['fill_transparency'];
    ['name_transparency'] = 0;
    ['health_transparency'] = 0;
    ['shimmer_transparency'] = 0;
    ['weapon_icon_transparency'] = config['info']['icon_transparency'];
    ['weapon_name_transparency'] = 0;
    ['weapon_ammo_transparency'] = 0;
    ['weapon_reload_transparency'] = 0;
    ['font'] = 'ProggyClean';
};

local settings_state = {};

for key, value in next, settings_defaults do
    settings_state[key] = value;
end;

function funcs.settings:get(key)
    return settings_state[key];
end;

function funcs.settings:set(key, value)
    local default = settings_defaults[key];

    if default == nil or typeof(value) ~= typeof(default) then
        return;
    end;

    settings_state[key] = value;

    if key == 'font' then
        local new_font = getgenv().fonts[value];
        if new_font then
            variables['font'] = new_font;
            for _, entity in next, variables['entities'] do
                if entity.name_label then
                    entity.name_label.FontFace = new_font;
                end;
                if entity.health_label then
                    entity.health_label.FontFace = new_font;
                end;
                if entity.info_name then
                    entity.info_name.FontFace = new_font;
                end;
                if entity.info_ammo then
                    entity.info_ammo.FontFace = new_font;
                end;
                if entity.info_reload then
                    entity.info_reload.FontFace = new_font;
                end;
            end;
        end;
    end;
end;

function funcs.settings:refresh_colors()
    local box_color = settings_state['box_color'];
    local shimmer_color = settings_state['shimmer_color'];
    local fill_color = settings_state['fill_color'];
    local name_color = settings_state['name_color'];
    local weapon_color = settings_state['weapon_color'];

    local box_color2 = settings_state['box_color2'];
    local shimmer_color2 = settings_state['shimmer_color2'];
    local fill_color2 = settings_state['fill_color2'];
    local name_color2 = settings_state['name_color2'];
    local health_color2 = settings_state['health_color2'];

    local weapon_icon_color = settings_state['weapon_icon_color'];
    local weapon_name_color = settings_state['weapon_name_color'];
    local weapon_ammo_color = settings_state['weapon_ammo_color'];
    local weapon_reload_color = settings_state['weapon_reload_color'];

    variables['stroke_shimmer'] = funcs.helpers:create_stroke_sequence(box_color, shimmer_color, box_color2, shimmer_color2);
    variables['name_gradient'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), name_color2, 2);
    variables['fill_sequence'] = funcs.helpers:create_fill_sequence(fill_color, fill_color2);
    variables['bar_shimmer'] = funcs.helpers:create_wave_sequence(Color3.new(shimmer_dim, shimmer_dim, shimmer_dim), health_color2, config['health']['bar_bands']);
    variables['weapon_icon_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), settings_state['weapon_icon_color2'], 2);
    variables['weapon_name_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), settings_state['weapon_name_color2'], 2);
    variables['weapon_ammo_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), settings_state['weapon_ammo_color2'], 2);
    variables['weapon_reload_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), settings_state['weapon_reload_color2'], 2);

    for _, entity in next, variables['entities'] do
        entity.spin_gradient.Color = variables['stroke_shimmer'];
        entity.name_gradient.Color = variables['name_gradient'];
        entity.fill_gradient.Color = variables['fill_sequence'];
        entity.name_label.TextColor3 = name_color;

        if entity.bar_gradient then
            entity.bar_gradient.Color = variables['bar_shimmer'];
        end;

        if entity.info_name then
            entity.info_name.TextColor3 = weapon_name_color;
        end;

        if entity.info_ammo then
            entity.info_ammo.TextColor3 = weapon_ammo_color;
        end;

        if entity.info_reload then
            entity.info_reload.TextColor3 = weapon_reload_color;
        end;

        if entity.icon then
            entity.icon.ImageColor3 = weapon_icon_color;
            entity.icon.ImageTransparency = settings_state['weapon_icon_transparency'];
        end;

        entity.name_label.TextTransparency = settings_state['name_transparency'];
        entity.box_stroke.Transparency = settings_state['shimmer_transparency'];
        entity.border_strokes[1].Transparency = settings_state['box_transparency'];
        entity.border_strokes[2].Transparency = settings_state['box_transparency'];

        if entity.health_fill then
            entity.health_fill.BackgroundTransparency = settings_state['health_transparency'];
        end;

        if entity.info_name then
            entity.info_name.TextTransparency = settings_state['weapon_name_transparency'];
        end;

        if entity.info_ammo then
            entity.info_ammo.TextTransparency = settings_state['weapon_ammo_transparency'];
        end;

        if entity.info_reload then
            entity.info_reload.TextTransparency = settings_state['weapon_reload_transparency'];
        end;

        if entity.info_name_gradient then
            entity.info_name_gradient.Color = variables['weapon_name_sequence'];
            entity.info_ammo_gradient.Color = variables['weapon_ammo_sequence'];
            entity.info_reload_gradient.Color = variables['weapon_reload_sequence'];
        end;

        if entity.icon_gradient then
            entity.icon_gradient.Color = variables['weapon_icon_sequence'];
        end;

        if entity.health_fill and entity.last_max > 0 then
            local ratio = math.clamp(entity.last_health / entity.last_max, 0, 1);

            entity.health_fill.BackgroundColor3 = funcs.helpers:get_health_color(ratio);
        end;
    end;
end;

environment.boundingboxesp = {
    ['set'] = function(key, value)
        funcs.settings:set(key, value);
    end;
    ['get'] = function(key)
        return funcs.settings:get(key);
    end;
    ['cleanup'] = funcs.core.cleanup;
};

local box_color = funcs.settings:get('box_color');

variables['fill_sequence'] = funcs.helpers:create_fill_sequence(funcs.settings:get('fill_color'), funcs.settings:get('fill_color2'));
variables['last_box_color'] = box_color;
variables['last_shimmer_color'] = funcs.settings:get('shimmer_color');
variables['last_fill_color'] = funcs.settings:get('fill_color');
variables['last_name_color'] = funcs.settings:get('name_color');
variables['last_health_color'] = funcs.settings:get('health_color');
variables['last_weapon_color'] = funcs.settings:get('weapon_color');
variables['last_box_color2'] = funcs.settings:get('box_color2');
variables['last_shimmer_color2'] = funcs.settings:get('shimmer_color2');
variables['last_fill_color2'] = funcs.settings:get('fill_color2');
variables['last_name_color2'] = funcs.settings:get('name_color2');
variables['last_health_color2'] = funcs.settings:get('health_color2');
variables['stroke_shimmer'] = funcs.helpers:create_stroke_sequence(box_color, funcs.settings:get('shimmer_color'), funcs.settings:get('box_color2'), funcs.settings:get('shimmer_color2'));
variables['name_gradient'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), funcs.settings:get('name_color2'), 2);
variables['bar_shimmer'] = funcs.helpers:create_wave_sequence(Color3.new(shimmer_dim, shimmer_dim, shimmer_dim), funcs.settings:get('health_color2'), config['health']['bar_bands']);
variables['weapon_icon_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), funcs.settings:get('weapon_icon_color2'), 2);
variables['weapon_name_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), funcs.settings:get('weapon_name_color2'), 2);
variables['weapon_ammo_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), funcs.settings:get('weapon_ammo_color2'), 2);
variables['weapon_reload_sequence'] = funcs.helpers:create_wave_sequence(Color3.new(1, 1, 1), funcs.settings:get('weapon_reload_color2'), 2);
variables['text_shimmer'] = funcs.helpers:create_wave_sequence(Color3.new(shimmer_dim, shimmer_dim, shimmer_dim), config['colors']['white'], config['health']['text_bands']);
variables['font'] = getgenv().fonts[settings_state['font']];

variables['connections'][1] = workspace:GetPropertyChangedSignal('CurrentCamera'):Connect(function()
    current_camera = workspace.CurrentCamera;
end);

for _, player in next, players:GetPlayers() do
    funcs.entity:track(player);
end;

variables['connections'][2] = players.PlayerAdded:Connect(function(player)
    funcs.entity:track(player);
end);

variables['connections'][3] = players.PlayerRemoving:Connect(function(player)
    funcs.entity:untrack(player);
end);

variables['connections'][4] = players.PlayerAdded:Connect(function(player)
    task.defer(function()
        funcs.entity:track(player);
    end);
end);

task.spawn(function()
    while variables['error_count'] >= 0 do
        task.wait(2);

        if funcs.settings:get('enabled') then
            for _, player in next, players:GetPlayers() do
                if player ~= local_player and not variables['entities'][player] then
                    funcs.entity:track(player);
                end;
            end;
        end;
    end;
end)

local function NativeCore()
    funcs.core:update();
end

run_service:BindToRenderStep('BoundingBoxESP', Enum.RenderPriority.Camera.Value + 1, function()
    local ok, err = pcall(NativeCore);

    if not ok then
        variables['error_count'] = variables['error_count'] + 1;

        if variables['error_count'] == 1 or variables['error_count'] % 60 == 0 then
            warn('report this ' .. tostring(err));
        end
    end
end);
end

do -- Override Weapon Status
local original_statuses = {};



RunService.Heartbeat:Connect(function()
    local settings = getgenv().eteritum.override_weapon_status;
    if not settings.enable or (settings.status ~= 'Prime' and settings.status ~= 'Contraband') then
for item, original in next, original_statuses do
        item.Status = original.Status;
    end;
    table.clear(original_statuses);
        return;
    end;

    for _, item in next, ItemLibrary.Items do
        if type(item) == 'table' then
            if not original_statuses[item] then
                original_statuses[item] = { Status = item.Status };
            end;
            item.Status = settings.status;
        end;
    end;
end);


end

local old_toggle_pov = CameraController.CameraState.TogglePOV; CameraController.CameraState.TogglePOV = function(...)
    if getgenv().eteritum.third_person.enable then
        return
    end
    return old_toggle_pov(...)
end

RunService.Heartbeat:Connect(function()
    if not getgenv().eteritum.third_person.enable then
        CameraController:SetThirdPersonOverride(false)
        return
    end

    if getgenv().eteritum.third_person.aim_type == "in" and localfighter.EquippedItem and localfighter.EquippedItem:Get("IsAiming") then
        CameraController:SetThirdPersonOverride(false)
        return
    end

    CameraController:SetThirdPersonOverride(true)

    local states = CameraController.CameraState.States
    local state = CameraController.CameraState:GetPublicState()
    local want_unlocked = getgenv().eteritum.third_person.unlock_mouse
    local want_state = want_unlocked and states.ThirdPersonUnlockedMouse or states.ThirdPerson

    if state ~= want_state then
        old_toggle_pov(CameraController.CameraState)
    end

    CameraController._pov_spring.Target = Vector3.new(getgenv().eteritum.third_person.x, getgenv().eteritum.third_person.y, getgenv().eteritum.third_person.z)
    CameraController._pov_spring.Value  = Vector3.new(getgenv().eteritum.third_person.x, getgenv().eteritum.third_person.y, getgenv().eteritum.third_person.z)
end)

table.insert(Library.OnUnload, function()
    CameraController.CameraState.TogglePOV = old_toggle_pov
end)



RunService.Heartbeat:Connect(function()

    local duel = localfighter and localfighter.ClientDuel

    if getgenv().eteritum.auto_ban_map.enable then
        if not vote_remote then return end

        if getgenv().eteritum.auto_ban_map.ban_map ~= '' then
            vote_remote:FireServer(getgenv().eteritum.auto_ban_map.ban_map)
            task.wait(0.1)
        end

        if not getgenv().eteritum.auto_ban_weapons.enable then
            return
        end
    end

    if getgenv().eteritum.auto_ban_weapons.enable then
        if not vote_remote then return end

        local weapons = { getgenv().eteritum.auto_ban_weapons.first_ban, getgenv().eteritum.auto_ban_weapons.second_ban }

        for _, weapon in next, weapons do
            if weapon ~= '' then
                vote_remote:FireServer(weapon)
                task.wait(0.1)
            end
        end
    end
end)




local WeatherChanger = {}
do
    function WeatherChanger:init()
        self.active = false
        self.main = nil
        self.selected = {'Snow'}
        self.config = getgenv().eteritum.world.weather

        self.snow = Instance.new('Part')
        local snow = self.snow
        snow.Size = Vector3.new(100, 1, 100)
        snow.Transparency = 1
        snow.CanCollide = false
        snow.CanQuery = false
        snow.CanTouch = false
        snow.Anchored = true

        self.snow_particle = Instance.new('ParticleEmitter', snow)
        local snow_particle = self.snow_particle
        local fallTime = (20 + 10) / self.config.speed
        snow_particle.Texture = 'rbxassetid://118641183'
        snow_particle.Rate = self.config.rate
        snow_particle.Lifetime = NumberRange.new(
            fallTime * 1.05, fallTime * 1.35
        )
        snow_particle.Speed = NumberRange.new(
            self.config.speed * 0.85, self.config.speed * 1.15
        )
        snow_particle.SpreadAngle = Vector2.new(8,8)
        snow_particle.Drag = 0.2
        snow_particle.Acceleration = Vector3.new(0, -6, 0)
        snow_particle.EmissionDirection = Enum.NormalId.Bottom
        snow_particle.Rotation = NumberRange.new(0, 360)
        snow_particle.RotSpeed = NumberRange.new(-20, 20)
        snow_particle.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, self.config.size * 0.8),
            NumberSequenceKeypoint.new(0.5, self.config.size),
            NumberSequenceKeypoint.new(1, self.config.size * 0.75)
        })
        snow_particle.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.12, 0.05),
            NumberSequenceKeypoint.new(0.88, 0.05),
            NumberSequenceKeypoint.new(1, 1)
        })
        snow_particle.Enabled = true

        self.rain = Instance.new('Part')
        local rain = self.rain
        rain.Size = Vector3.new(100, 1, 100)
        rain.Transparency = 1
        rain.CanCollide = false
        rain.CanQuery = false
        rain.CanTouch = false
        rain.Anchored = true

        self.rain_particle = Instance.new('ParticleEmitter', rain)
        local rain_particle = self.rain_particle
        rain_particle.Name = "Rain1"
        rain_particle.Texture = "rbxassetid://3806148993"
        rain_particle.Enabled = true
        rain_particle.LightEmission = 1
        rain_particle.LightInfluence = 0
        rain_particle.Orientation = Enum.ParticleOrientation.FacingCamera
        rain_particle.Rate = 15000
        rain_particle.Lifetime = NumberRange.new(1.1, 1.1)
        rain_particle.Rotation = NumberRange.new(0, 0)
        rain_particle.RotSpeed = NumberRange.new(0, 0)
        rain_particle.Speed = NumberRange.new(200, 200)
        rain_particle.Squash = NumberSequence.new(0)
        rain_particle.SpreadAngle = Vector2.new(0, 0)
        rain_particle.EmissionDirection = Enum.NormalId.Bottom
        rain_particle.Size = NumberSequence.new(3)
        rain_particle.Transparency = NumberSequence.new(0)
    end 

    function WeatherChanger:Start()
        if self.active then return end
        self.active = true

        self.main = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function(deltaTime)
            local selected = self.config.selected
            local has_snow = false
            local has_rain = false

            if type(selected) == "table" then
                for _, v in next, selected do
                    if v == "Snow" then has_snow = true end
                    if v == "Rain" then has_rain = true end
                end
            else
                if selected == "Snow" then has_snow = true end
                if selected == "Rain" then has_rain = true end
            end

            local size = self.config.size
            local rate = self.config.rate
            local speed = self.config.speed
            local color = self.config.color
            local dirty = size ~= self.last_size or rate ~= self.last_rate or speed ~= self.last_speed or color ~= self.last_color

            if dirty then
                self.last_size = size
                self.last_rate = rate
                self.last_speed = speed
                self.last_color = color

                local fallTime = (20 + 10) / speed
                local sequence = ColorSequence.new(color)

                self.snow_particle.Size = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, size * 0.8),
                    NumberSequenceKeypoint.new(0.5, size),
                    NumberSequenceKeypoint.new(1, size * 0.75)
                })
                self.snow_particle.Rate = rate
                self.snow_particle.Lifetime = NumberRange.new(fallTime * 1.05, fallTime * 1.35)
                self.snow_particle.Speed = NumberRange.new(speed * 0.85, speed * 1.15)
                self.snow_particle.Color = sequence

                self.rain_particle.Color = sequence
                self.rain_particle.Rate = rate
                self.rain_particle.Speed = NumberRange.new(speed * 40, speed * 40)
                self.rain_particle.Size = NumberSequence.new(size)
            end

            local origin = workspace.CurrentCamera.CFrame.Position + Vector3.new(0, 20, 0)

            if has_snow then
                self.snow.Position = origin
                self.snow.Parent = workspace
            else
                self.snow.Parent = nil
            end

            if has_rain then
                self.rain.Position = origin
                self.rain.Parent = workspace
            else
                self.rain.Parent = nil
            end
        end))
    end

    function WeatherChanger:Stop()
        if not self.active then return end
        self.active = false
        self.snow.Parent = nil
        self.rain.Parent = nil
        if self.main then
            self.main:Disconnect()
            self.main = nil
        end
    end 
    end

WeatherChanger:init()

local SkyboxChanger = {}
do
    function SkyboxChanger:init()
        self.default_properties = {}
        self.skyboxes = {
            ["Deep Space"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=15962101128",
                SkyboxDn = "http://www.roblox.com/asset/?id=15970246218",
                SkyboxFt = "http://www.roblox.com/asset/?id=15962101128",
                SkyboxLf = "http://www.roblox.com/asset/?id=15962101128",
                SkyboxRt = "http://www.roblox.com/asset/?id=15962101128",
                SkyboxUp = "http://www.roblox.com/asset/?id=15962901054"
            },
            ["Vaporwave"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=159248188",
                SkyboxDn = "http://www.roblox.com/asset/?id=159248183",
                SkyboxFt = "http://www.roblox.com/asset/?id=159248187",
                SkyboxLf = "http://www.roblox.com/asset/?id=159248173",
                SkyboxRt = "http://www.roblox.com/asset/?id=159248192",
                SkyboxUp = "http://www.roblox.com/asset/?id=159248176"
            },
            ["Clouds"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=5487778646",
                SkyboxDn = "http://www.roblox.com/asset/?id=5487764867",
                SkyboxFt = "http://www.roblox.com/asset/?id=5487778646",
                SkyboxLf = "http://www.roblox.com/asset/?id=5487778646",
                SkyboxRt = "http://www.roblox.com/asset/?id=5487778646",
                SkyboxUp = "http://www.roblox.com/asset/?id=5487762943"
            },
            ["Twilight"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=158516797",
                SkyboxDn = "http://www.roblox.com/asset/?id=158516788",
                SkyboxFt = "http://www.roblox.com/asset/?id=158516797",
                SkyboxLf = "http://www.roblox.com/asset/?id=158516797",
                SkyboxRt = "http://www.roblox.com/asset/?id=158516797",
                SkyboxUp = "http://www.roblox.com/asset/?id=158516792"
            },
            ["Redshift"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=151165214",
                SkyboxDn = "http://www.roblox.com/asset/?id=151165197",
                SkyboxFt = "http://www.roblox.com/asset/?id=151165224",
                SkyboxLf = "http://www.roblox.com/asset/?id=151165191",
                SkyboxRt = "http://www.roblox.com/asset/?id=151165206",
                SkyboxUp = "http://www.roblox.com/asset/?id=151165227"
            },
            ["Aesthetic Night"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=16269815885",
                SkyboxDn = "http://www.roblox.com/asset/?id=16269839652",
                SkyboxFt = "http://www.roblox.com/asset/?id=16269798011",
                SkyboxLf = "http://www.roblox.com/asset/?id=16269813852",
                SkyboxRt = "http://www.roblox.com/asset/?id=16269814948",
                SkyboxUp = "http://www.roblox.com/asset/?id=16269829700"
            },
            ["Pink Sky"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=271042516",
                SkyboxDn = "http://www.roblox.com/asset/?id=271077243",
                SkyboxFt = "http://www.roblox.com/asset/?id=271042556",
                SkyboxLf = "http://www.roblox.com/asset/?id=271042310",
                SkyboxRt = "http://www.roblox.com/asset/?id=271042467",
                SkyboxUp = "http://www.roblox.com/asset/?id=271077958"
            },
            ["Green Sky"] = {
                SkyboxBk = "rbxassetid://921882045",
                SkyboxDn = "rbxassetid://921881907",
                SkyboxFt = "rbxassetid://921882121",
                SkyboxLf = "rbxassetid://921881811",
                SkyboxRt = "rbxassetid://921881989",
                SkyboxUp = "rbxassetid://921882259"
            },
            ["Purple"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=159454299",
                SkyboxDn = "http://www.roblox.com/asset/?id=159454296",
                SkyboxFt = "http://www.roblox.com/asset/?id=159454299",
                SkyboxLf = "http://www.roblox.com/asset/?id=159454299",
                SkyboxRt = "http://www.roblox.com/asset/?id=159454299",
                SkyboxUp = "http://www.roblox.com/asset/?id=159454288"
            },
            ["Aesthetic"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=1417494030",
                SkyboxDn = "http://www.roblox.com/asset/?id=1417494146",
                SkyboxFt = "http://www.roblox.com/asset/?id=1417494030",
                SkyboxLf = "http://www.roblox.com/asset/?id=1417494030",
                SkyboxRt = "http://www.roblox.com/asset/?id=1417494030",
                SkyboxUp = "http://www.roblox.com/asset/?id=1417494643"
            },
            ["Among Us"] = {
                SkyboxBk = "http://www.roblox.com/asset/?id=2670643365",
                SkyboxDn = "http://www.roblox.com/asset/?id=2670643365",
                SkyboxFt = "http://www.roblox.com/asset/?id=2670643365",
                SkyboxLf = "http://www.roblox.com/asset/?id=2670643365",
                SkyboxRt = "http://www.roblox.com/asset/?id=2670643365",
                SkyboxUp = "http://www.roblox.com/asset/?id=2670643365"
            }
        }

        local sky = Lighting:FindFirstChildOfClass("Sky")
        if sky then
            self.default_properties.SkyboxBk = sky.SkyboxBk
            self.default_properties.SkyboxDn = sky.SkyboxDn
            self.default_properties.SkyboxFt = sky.SkyboxFt
            self.default_properties.SkyboxLf = sky.SkyboxLf
            self.default_properties.SkyboxRt = sky.SkyboxRt
            self.default_properties.SkyboxUp = sky.SkyboxUp
        end
    end

    function SkyboxChanger:update()
        local config = getgenv().eteritum.world.skybox

        if not config.enabled then
            self:restore()
            return
        end

        local sky = Lighting:FindFirstChildOfClass("Sky")
        if not sky then return end

        local skybox_data = self.skyboxes[config.selected]
        if not skybox_data then return end

        sky.SkyboxBk = skybox_data.SkyboxBk
        sky.SkyboxDn = skybox_data.SkyboxDn
        sky.SkyboxFt = skybox_data.SkyboxFt
        sky.SkyboxLf = skybox_data.SkyboxLf
        sky.SkyboxRt = skybox_data.SkyboxRt
        sky.SkyboxUp = skybox_data.SkyboxUp
    end

    function SkyboxChanger:restore()
        local sky = Lighting:FindFirstChildOfClass("Sky")
        if not sky then return end

        for prop, val in next, self.default_properties do
            sky[prop] = val
        end
    end

    function SkyboxChanger:getSkyboxList()
        local list = {}
        for name in next, self.skyboxes do
            table.insert(list, name)
        end
        return list
    end

    SkyboxChanger:init()
end

local AtmosphereChanger = {}
do
    function AtmosphereChanger:init()
        self.created_atmosphere = nil
    end

    function AtmosphereChanger:update()
        local config = getgenv().eteritum.world.atmosphere

        if not config.enabled then
            if self.created_atmosphere then
                self.created_atmosphere:Destroy()
                self.created_atmosphere = nil
            end
            return
        end

        local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
        if not atmo then
            atmo = Instance.new("Atmosphere")
            atmo.Name = "EteritumAtmosphere"
            atmo.Parent = Lighting
            self.created_atmosphere = atmo
        end

        atmo.Density = config.density
        atmo.Offset = config.offset
        atmo.Glare = config.glare
        atmo.Haze = config.haze
        atmo.Color = config.color
        atmo.Decay = config.decay
    end

    AtmosphereChanger:init()
end

task.spawn(function()
    local last_sky, last_atmosphere

    while task.wait(0.5) do
        local skybox = getgenv().eteritum.world.skybox
        local atmosphere = getgenv().eteritum.world.atmosphere

        if skybox.enabled then
            local sky = Lighting:FindFirstChildOfClass('Sky')

            if sky ~= last_sky then
                last_sky = sky

                SkyboxChanger:update()
            end
        else
            last_sky = nil
        end

        if atmosphere.enabled then
            local atmo = Lighting:FindFirstChildOfClass('Atmosphere')

            if atmo ~= last_atmosphere then
                last_atmosphere = atmo

                AtmosphereChanger:update()
            end
        else
            last_atmosphere = nil
        end
    end
end)

local AssetService = cloneref(game:GetService('AssetService'))
local EnginePlayers = cloneref(game:GetService('Players'))


local ViewModelsFolder = workspace:FindFirstChild('ViewModels')
local FirstPerson = ViewModelsFolder and ViewModelsFolder:FindFirstChild('FirstPerson')

local ViewmodelChams = {}
do
    function ViewmodelChams:init()
        self.enabled = false
        self.fill_color = Color3.new(1, 1, 1)
        self.outline_color = Color3.new(1, 1, 1)
        self.fill_transparency = 0.5
        self.outline_transparency = 0
        self.through_walls = false
        self.cached_highlight = nil
    end

    function ViewmodelChams:invertColor(color, transparency)
        return transparency <= 1 and color or Color3.new(1 - color.R, 1 - color.G, 1 - color.B)
    end

    function ViewmodelChams:reset()
        local fighter = FighterController.LocalFighter
        if not fighter then return end

        local equipped = fighter.EquippedItem
        if not equipped then return end

        local viewmodel = equipped.ViewModel
        if not viewmodel then return end

        local highlight = viewmodel._highlight
        if not highlight then return end

        viewmodel._highlight = nil
        task.delay(0.1, highlight.Destroy, highlight)
    end

    function ViewmodelChams:updateHighlight(viewmodel)
        local highlight = viewmodel._highlight
        if self.enabled and highlight and self.cached_highlight ~= highlight then
            self.cached_highlight = highlight

            highlight.DepthMode = self.through_walls
                and Enum.HighlightDepthMode.AlwaysOnTop
                or Enum.HighlightDepthMode.Occluded

            highlight.OutlineColor = self.outline_color
            highlight.FillColor = self:invertColor(self.fill_color, self.fill_transparency)
            highlight.OutlineTransparency = math.min(self.outline_transparency, 0.99)
            highlight.FillTransparency = self.fill_transparency
        end
    end

    ViewmodelChams:init()
end

local Knife = {}
do
    function Knife:Calculate(Target)
        if not Target or not Target:FindFirstChild("HumanoidRootPart") then
            return nil
        end

        local Root = Target:FindFirstChild("HumanoidRootPart")
        local TargetCFrame = Root.CFrame
        local TargetLook = TargetCFrame.LookVector
        local TargetYaw = math.atan2(TargetLook.X, TargetLook.Z)
        local BackstabYaw = TargetYaw + math.pi

        while BackstabYaw > math.pi do
            BackstabYaw = BackstabYaw - (2 * math.pi)
        end
        while BackstabYaw < -math.pi do
            BackstabYaw = BackstabYaw + (2 * math.pi)
        end

        return BackstabYaw
    end

    function Knife:IsValid(Entity)
        return Entity.Character and Entity.Character:FindFirstChild('HumanoidRootPart') and Entity:GetAttribute('TeamID') ~= LocalPlayer:GetAttribute('TeamID')
    end

    function Knife:Closest()
        local LocalRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not LocalRoot then
            return nil
        end

        local BestTarget = nil
        local BestDistance = math.huge

        for _, Other in Players:GetPlayers() do
            if Other == LocalPlayer then continue end
            if not Knife:IsValid(Other) then continue end

            local Root = Other.Character:FindFirstChild("HumanoidRootPart")
            local Distance = (Root.Position - LocalRoot.Position).Magnitude
            if Distance < BestDistance then
                BestDistance = Distance
                BestTarget = Other.Character
            end
        end

        local ShootingRange = Workspace:FindFirstChild("ShootingRangeEntities")
        if ShootingRange then
            for _, Model in ShootingRange:GetChildren() do
                if Model:IsA("Model") then
                    local Humanoid = Model:FindFirstChildOfClass("Humanoid")
                    if Humanoid and Humanoid.Health > 0 and Model:GetAttribute('TeamID') ~= LocalPlayer:GetAttribute('TeamID') then
                        local Root = Model:FindFirstChild("HumanoidRootPart")
                        if Root then
                            local Distance = (Root.Position - LocalRoot.Position).Magnitude
                            if Distance < BestDistance then
                                BestDistance = Distance
                                BestTarget = Model
                            end
                        end
                    end
                end
            end
        end

        return BestTarget
    end
end



-- 命中标记：以前在启动时用 filtergc 扫全部函数，换成按需安装。
-- 首次打开开关时先找直接方法，找不到才退回一次 filtergc。
local WXHUB_EnsureImpactHook
do
	local Hooked = setmetatable({}, { __mode = "k" })
	local MarkerOriginals = setmetatable({}, { __mode = "k" })
	local MarkerObjects = setmetatable({}, { __mode = "k" })

	local function InstallImpactHook(Fn)
		if type(Fn) ~= "function" or Hooked[Fn] then
			return false
		end

		if isfunctionhooked and isfunctionhooked(Fn) then
			return false
		end

		local Old
		local Wrapper = function(...)
			local Args = { ... }
			local Object = Args[1]

			if type(Object) == "table" then
				if getgenv().eteritum.firing.no_impact_markers then
					if MarkerOriginals[Object] == nil then
						MarkerOriginals[Object] = Object._ImpactMarkers
					end

					MarkerObjects[Object] = true
					Object._ImpactMarkers = function() end
				elseif MarkerObjects[Object] then
					Object._ImpactMarkers = MarkerOriginals[Object]
					MarkerObjects[Object] = nil
				end
			end

			return Old(...)
		end

		local Ok, Result = pcall(hookfunction, Fn, Wrapper)
		if Ok then
			Old = Result
			Hooked[Fn] = true
		else
			warn('[WX HUB] 命中标记 hook 安装失败')
		end

		return Ok
	end

	local function TryClass(Class)
		if type(Class) ~= "table" then
			return 0
		end

		local Count = 0
		local Direct = rawget(Class, "_ShootEffect")
		if InstallImpactHook(Direct) then
			Count = Count + 1
		end

		local Meta = getmetatable(Class)
		local Proto = type(Meta) == "table" and rawget(Meta, "__index") or nil
		if type(Proto) == "table" then
			if InstallImpactHook(rawget(Proto, "_ShootEffect")) then
				Count = Count + 1
			end
		end

		return Count
	end

	local Done = false

	WXHUB_EnsureImpactHook = function()
		if Done then
			return
		end

		Done = true

		local Found = 0
		for _, Class in ipairs({ Gun, ClientItem, ReplicatedClass }) do
			Found = Found + TryClass(Class)
		end

		if Found == 0 and filtergc then
			local Ok, List = pcall(filtergc, 'function', {
				IgnoreExecutor = true,
				Name = '_ShootEffect'
			}, false)

			if Ok and type(List) == 'table' then
				for _, Fn in ipairs(List) do
					if InstallImpactHook(Fn) then
						Found = Found + 1
					end
				end
			end
		end
	end
end
getgenv().WXHUB_EnsureImpactHook = WXHUB_EnsureImpactHook

local sdadsasd; sdadsasd = hookfunction(localfighter.Get, LPH_NO_VIRTUALIZE(function(...)
local args = {...}
if getgenv().eteritum.removal.no_freeze and args[2] == "IsFrozen" then
return false
end
return sdadsasd(...)
end)) 

local ViewmodelOffset = {}
do
    function ViewmodelOffset:init()
        self.enabled = false
        self.x = 0
        self.y = 0
        self.z = 0
    end

    function ViewmodelOffset:apply(viewmodel)
        if not self.enabled then
            if viewmodel.Info then
                viewmodel:OverrideRootPartOffset(nil)
            end
            return
        end

        if viewmodel.Info and viewmodel.Info.RootPartOffset then
            viewmodel:OverrideRootPartOffset(
                viewmodel.Info.RootPartOffset * CFrame.new(self.x, self.y, self.z)
            )
        end
    end

    ViewmodelOffset:init()
end

local ViewmodelAnimations = {}
do
    function ViewmodelAnimations:init()
        self.hooked_animators = {}
    end

    function ViewmodelAnimations:hookAnimator(viewmodel)
        local animator = rawget(viewmodel, "Animator")
        if not animator or self.hooked_animators[animator] then return end
        self.hooked_animators[animator] = true

        local mt = getmetatable(animator)
        local original = rawget(animator, "PlayAnimation") or (mt and rawget(mt, "PlayAnimation"))
        if not original then return end

        animator.PlayAnimation = function(anim_self, key, ...)
            if getgenv().eteritum.disable_animations.enable then
                local key_lower = tostring(key):lower()
                local selected = getgenv().eteritum.disable_animations.selected
                if table.find(selected, "Shoot") and key_lower:find("shoot") then
                    local v14 = anim_self:_AnimationKeyToName(key)
                    local v18 = v14 and AnimationLibrary.Info[v14]
                    if v18 and v18.SoundCallback then
                        local v17 = anim_self._animation_hashes[v14]
                        local v19 = v18.Speed
                        if not anim_self._animation_threads[v14] then
                            anim_self._animation_threads[v14] = {}
                        end
                        table.insert(anim_self._animation_threads[v14], task.defer(v18.SoundCallback, anim_self.ClientViewModel, v19, v17))
                    end
                    return
                end
                if table.find(selected, "Equip") and key_lower:find("equip") then return end
                if table.find(selected, "Reload") and key_lower:find("reload") then return end
                if table.find(selected, "Throw") and key_lower:find("throw") then return end
                if table.find(selected, "Charge") and key_lower:find("charge") then return end
                if table.find(selected, "Attack") and key_lower:find("attack") then return end
            end
            return original(anim_self, key, ...)
        end
    end

    function ViewmodelAnimations:apply(viewmodel, movement)
        local config = getgenv().eteritum.disable_animations

        if not config.enable then
            local animator = viewmodel.Animator
            if animator then
                local idle_track = animator:GetAnimationTrack(animator._idle_animation)
                if idle_track then
                    idle_track:AdjustSpeed(1)
                end
            end
            return
        end

        local selected = config.selected

        if table.find(selected, "Bobbing") then
            viewmodel._bobbing_value_spring.Value = Vector2.zero
            viewmodel._bobbing_value_spring.Target = Vector2.zero
            viewmodel._bobbing_speed_spring.Value = 0
            viewmodel._bobbing_speed_spring.Target = 0
            viewmodel._bobbing_tick = 0
        end

        if table.find(selected, "Landing") then
            viewmodel._landing_spring.Value = 0
            viewmodel._landing_spring.Target = 0
            viewmodel._jump_spring.Value = 0
            viewmodel._jump_spring.Target = 0
        end

        if table.find(selected, "Sway") then
            viewmodel._sway_spring.Value = Vector2.zero
            viewmodel._sway_spring.Target = Vector2.zero
            viewmodel._tilt_spring.Value = Vector2.zero
            viewmodel._tilt_spring.Target = Vector2.zero
        end

        if table.find(selected, "Equip") then
            viewmodel._equip_spring.Position = viewmodel._equip_spring.Target
            viewmodel._equip_spring.Velocity = 0
        end

        if table.find(selected, "Inspect") then
            viewmodel._inspect_spring.Position = viewmodel._inspect_spring.Target
            viewmodel._inspect_spring.Velocity = 0
        end

        if table.find(selected, "Sliding") and movement then
            movement.IsSliding = false
        end

        if table.find(selected, "Shoot") then
            viewmodel._recoil_spring.Value = Vector3.zero
            viewmodel._recoil_spring.Target = Vector3.zero
            viewmodel._unrecoil_spring.Value = Vector3.zero
            viewmodel._unrecoil_spring.Target = Vector3.zero
        end

        if table.find(selected, "Impulse") then
            viewmodel._impulse_position_spring.Value = Vector3.zero
            viewmodel._impulse_position_spring.Target = Vector3.zero
        end

        if table.find(selected, "Aim") then
            viewmodel._aim_spring.Position = viewmodel._aim_spring.Target
            viewmodel._aim_spring.Velocity = 0
        end

        if table.find(selected, "Sprint") and movement then
            movement.IsActuallySprinting = false
        end

        local animator = viewmodel.Animator
        if animator then
            local idle_track = animator:GetAnimationTrack(animator._idle_animation)
            if idle_track then
                if table.find(selected, "Idle") then
                    idle_track:AdjustSpeed(0)

                else
                    idle_track:AdjustSpeed(1)
                end
            end
        end
    end

    ViewmodelAnimations:init()
end

local OriginalViewmodelUpdate = ClientViewModel.Update; ClientViewModel.Update = function(viewmodel, delta, movement, state, ...)
    if viewmodel.ClientItem and viewmodel.ClientItem.ClientFighter and viewmodel.ClientItem.ClientFighter.IsLocalPlayer then
        ViewmodelAnimations:hookAnimator(viewmodel)
        ViewmodelAnimations:apply(viewmodel, movement)
        ViewmodelOffset:apply(viewmodel)
    end

    local result = OriginalViewmodelUpdate(viewmodel, delta, movement, state, ...)

    if viewmodel.ClientItem.ClientFighter.IsLocalPlayer then
        ViewmodelChams:updateHighlight(viewmodel)
    end

    return result
end


RunService.Heartbeat:Connect(function()
if not getgenv().eteritum.removal.remove_smoke then
    return
end
for _,v in workspace:GetChildren() do
if v:IsA("BasePart") and v.Name == "Smoke Grenade" then
v:Destroy()
end
end
end)

RunService.Heartbeat:Connect(function()
if getgenv().eteritum.grab_drops.enabled then
    for _,v in workspace:GetChildren() do
        if v:IsA("BasePart") and v.Name == "_drop" and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                firetouchinterest(LocalPlayer.Character.HumanoidRootPart, v, 0);
                firetouchinterest(LocalPlayer.Character.HumanoidRootPart, v, 1);
        end
    end
end
end)


RunService.Heartbeat:Connect(function()
if getgenv().eteritum.grab_drops.enabled then
    for _,v in workspace:GetChildren() do
        if v:IsA("BasePart") and v.Name == "_drop" and LocalPlayer.Character:FindFirstChild("HumanoidRootPart") then
                firetouchinterest(LocalPlayer.Character.HumanoidRootPart, v, 0);
                firetouchinterest(LocalPlayer.Character.HumanoidRootPart, v, 1);
        end
    end
end
end)

local respawntick = tick()
game:service'RunService'.Heartbeat:Connect(function()
if getgenv().eteritum.auto_respawn.enabled then
if tick() - respawntick >= getgenv().eteritum.auto_respawn.delay then
ReplicatedStorage.Remotes.Duels.RespawnNow:FireServer()
respawntick = tick()
end 
end
end)

-- 枪口弹道：原来在启动时 for _,v in getgc() 扫整个堆，现在按需安装。
-- 优先用游戏的 Gun._LocalTracers 常量（最快且不依赖扫描），不行才兜底一次扫描。
local WXHUB_SetGunTracers
do
	local DirectHooked = false
	local DirectHooks = {}
	local Rewrite = nil

	local function HookDirect(Fn)
		if type(Fn) ~= "function" then
			return false
		end

		if isfunctionhooked and isfunctionhooked(Fn) then
			pcall(restorefunction, Fn)
		end

		local Old
		local Wrapper = function(...)
			if getgenv().eteritum.firing.remove_gun_tracers then
				return
			end

			return Old(...)
		end

		local Ok, Result = pcall(hookfunction, Fn, Wrapper)
		if not Ok then
			return false
		end

		Old = Result
		DirectHooks[#DirectHooks + 1] = Fn

		return true
	end

	local function TryClass(Class)
		if type(Class) ~= "table" then
			return false
		end

		if HookDirect(rawget(Class, "_Tracers")) then
			return true
		end

		local Meta = getmetatable(Class)
		local Proto = type(Meta) == "table" and rawget(Meta, "__index") or nil

		return type(Proto) == "table" and HookDirect(rawget(Proto, "_Tracers")) or false
	end

	local function RestoreRewrite()
		if not Rewrite then
			return
		end

		pcall(debug.setconstant, Rewrite.Fn, Rewrite.Index, Rewrite.Original)
		pcall(function()
			Gun[Rewrite.Alias] = nil
		end)

		Rewrite = nil
	end

	local function InstallRewrite()
		local LocalTracers = type(Gun) == "table" and rawget(Gun, "_LocalTracers") or nil

		if type(LocalTracers) ~= "function" or not debug.getconstants or not debug.setconstant then
			return false
		end

		for Index, Constant in debug.getconstants(LocalTracers) do
			if Constant == "_Tracers" then
				local Alias = "_Tracers\0WXHUB_NoGunTracers"
				local Ok = pcall(function()
					Gun[Alias] = function() end
					debug.setconstant(LocalTracers, Index, Alias)
				end)

				if Ok then
					Rewrite = { Fn = LocalTracers, Index = Index, Original = Constant, Alias = Alias }

					return true
				end

				break
			end
		end

		return false
	end

	local function InstallScanFallback()
		if not filtergc then
			return false
		end

		local Ok, List = pcall(filtergc, "function", {
			IgnoreExecutor = true,
			Name = "_Tracers"
		}, false)

		if not Ok or type(List) ~= "table" then
			return false
		end

		local Found = false

		for _, Fn in ipairs(List) do
			if islclosure and islclosure(Fn) then
				local Source = debug.info and debug.info(Fn, "s") or ""

				if tostring(Source):find("ItemTypes.Gun", 1, true) and HookDirect(Fn) then
					Found = true
				end
			end
		end

		return Found
	end

	local ScanTried = false

	WXHUB_SetGunTracers = function(Enabled)
		if DirectHooked then
			return
		end

		if not DirectHooked then
			DirectHooked = TryClass(Gun) or TryClass(ClientItem)
		end

		if DirectHooked then
			RestoreRewrite()

			return
		end

		if Enabled then
			if Rewrite or InstallRewrite() then
				return
			end

			if not ScanTried then
				ScanTried = true

				if InstallScanFallback() then
					DirectHooked = true
					return
				end
			end
		else
			RestoreRewrite()
		end
	end

	table.insert(Library.OnUnload, function()
		RestoreRewrite()

		for _, Fn in ipairs(DirectHooks) do
			pcall(restorefunction, Fn)
		end
	end)
end
getgenv().WXHUB_SetGunTracers = WXHUB_SetGunTracers


    local __PlayParticles; __PlayParticles = hookfunction(Utility.PlayParticles, LPH_NO_VIRTUALIZE(function(S: any, P: any)
        if getgenv().eteritum.firing.no_muzzle_flash and P.Name == "_muzzle" then
            return;
        end

        return __PlayParticles(S, P);
    end))
local originalcooldowns = {}

if isfunctionhooked(melee.StartShooting) then
    restorefunction(melee.StartShooting)
end

local old; old = hookfunction(melee.StartShooting, LPH_NO_VIRTUALIZE(function(...)
    local args = {...}
    local item = args[1]

    if not item or not item.Info then
        return old(...)
    end

    if not getgenv().eteritum.cooldowns.melee_enabled then
        if originalcooldowns[item] then
            item.Info.AttackCooldown = originalcooldowns[item]
        end

        return old(...)
    end

    if not originalcooldowns[item] then
        originalcooldowns[item] = item.Info.AttackCooldown
    end

    item.Info.AttackCooldown = originalcooldowns[item] * (getgenv().eteritum.cooldowns.melee_modifier / 100)

    return old(...)
end))



local oldflash; oldflash = hookfunction(flashbang.ReplicateFromServer, function(...)
local args = {...}
if getgenv().eteritum.removal.remove_flash and args[2] == "BlindEffect" then
return
end
return oldflash(...)
end)

local originaldashes = {}

task.spawn(LPH_NO_VIRTUALIZE(function()
while task.wait(0.25) do
local dash_modified = getgenv().eteritum.cooldowns.dash_enabled

if not dash_modified and next(originaldashes) == nil then
continue
end

for _,v in FighterController.LocalFighter.Items do
if v.Info and v.Info.DashCooldown then
if not originaldashes[v] then
originaldashes[v] = v.Info.DashCooldown
end

if dash_modified then
v.Info.DashCooldown = math.clamp(getgenv().eteritum.cooldowns.dash_modifier, 0, 100) / 100
else
v.Info.DashCooldown = originaldashes[v]
end
end
end
end
end))
local ViewmodelWireframe = {}
do
    function ViewmodelWireframe:init()
        self.enabled = false
        self.use_custom_color = false
        self.wireframe_color = Color3.new(1, 1, 1)
        self.thickness = 1
        self.cache = {}
        self.active_parts = {}
        self.current_gun = nil
        self.is_refreshing = false
    end

    function ViewmodelWireframe:generateWireframe(mesh_part, thickness)
        local cache_key = mesh_part.MeshId .. "_" .. tostring(thickness)
        if self.cache[cache_key] then
            return self.cache[cache_key]
        end

        local success, editable_mesh = pcall(function()
            return AssetService:CreateEditableMeshAsync(Content.fromUri(mesh_part.MeshId))
        end)

        if not success or not editable_mesh then
            return nil
        end

        local faces = {}
        for _, face_id in editable_mesh:GetFaces() do
            local verts = editable_mesh:GetFaceVertices(face_id)
            if #verts >= 3 then
                local positions = {}
                for i = 1, #verts do
                    positions[i] = editable_mesh:GetPosition(verts[i])
                end
                local normal = (positions[2] - positions[1]):Cross(positions[3] - positions[1])
                if normal.Magnitude >= 0.000001 then
                    table.insert(faces, {
                        faceId = face_id,
                        verts = verts,
                        positions = positions,
                        normal = normal.Unit
                    })
                end
            end
        end

        for _, face in faces do
            editable_mesh:RemoveFace(face.faceId)
        end
        editable_mesh:RemoveUnused()

        local half_wire_width = 0.00125 * thickness
        local emitted_edges = {}

        for _, face in faces do
            local verts = face.verts
            local normal_offset = face.normal * 0.001

            for i = 1, #verts do
                local next_i = i % #verts + 1
                local v1 = verts[i]
                local v2 = verts[next_i]
                local edge_key = v1 > v2 and v2 * 1000000 + v1 or v1 * 1000000 + v2

                if not emitted_edges[edge_key] then
                    emitted_edges[edge_key] = true

                    local p1 = face.positions[i]
                    local p2 = face.positions[next_i]
                    local dir = p2 - p1

                    if dir.Magnitude >= 0.000001 then
                        dir = dir.Unit
                        local side = face.normal:Cross(dir)

                        if side.Magnitude >= 0.000001 then
                            side = side.Unit
                            local fl = editable_mesh:AddVertex(p1 - side * half_wire_width + normal_offset)
                            local fr = editable_mesh:AddVertex(p1 + side * half_wire_width + normal_offset)
                            local sr = editable_mesh:AddVertex(p2 + side * half_wire_width + normal_offset)
                            local sl = editable_mesh:AddVertex(p2 - side * half_wire_width + normal_offset)

                            for _ = 1, 4 do
                                editable_mesh:AddColor(Color3.new(1, 1, 1), 1)
                            end

                            pcall(editable_mesh.AddTriangle, editable_mesh, fl, fr, sr)
                            pcall(editable_mesh.AddTriangle, editable_mesh, fl, sr, sl)
                        end
                    end
                end
            end
        end

        local content = Content.fromObject(editable_mesh)
        self.cache[cache_key] = content
        return content
    end

    function ViewmodelWireframe:applyToPart(part)
        if not part:IsA("MeshPart") then return end
        if self.active_parts[part] then return end

        local content = self:generateWireframe(part, self.thickness)
        if not content then return end

        self.active_parts[part] = {
            mesh = part.MeshContent,
            color = part.Color
        }

        part.MeshContent = content
        part.CastShadow = false

        if self.use_custom_color then
            part.Color = self.wireframe_color
        end
    end

    function ViewmodelWireframe:removeFromPart(part)
        if not self.active_parts[part] then return end
        if not part or not part.Parent then
            self.active_parts[part] = nil
            return
        end

        part.MeshContent = self.active_parts[part].mesh
        part.Color = self.active_parts[part].color
        self.active_parts[part] = nil
    end

    function ViewmodelWireframe:scanModel(model)
        for _, part in next, model:GetDescendants() do
            self:applyToPart(part)
        end
    end

    function ViewmodelWireframe:getGun()
        local prefix = LocalPlayer.Name .. " - "
        for _, model in next, FirstPerson:GetChildren() do
            if model.Name:sub(1, #prefix) == prefix then
                return model.ItemVisual
            end
        end
        return nil
    end

    function ViewmodelWireframe:update()
        if not self.enabled then return end
        if self.is_refreshing then return end

        local gun = self:getGun()
        if gun == self.current_gun then return end

        for part in next, self.active_parts do
            self:removeFromPart(part)
        end

        self.current_gun = gun
        if gun then
            self:scanModel(gun)
        end
    end

    function ViewmodelWireframe:updateColors()
        if not self.enabled then return end

        for part, data in next, self.active_parts do
            if part and part.Parent then
                if self.use_custom_color then
                    part.Color = self.wireframe_color
                else
                    part.Color = data.color
                end
            end
        end
    end

    function ViewmodelWireframe:refresh()
        if not self.enabled then return end
        if self.is_refreshing then return end

        self.is_refreshing = true

        local saved_gun = self.current_gun

        for part in next, self.active_parts do
            self:removeFromPart(part)
        end

        if saved_gun then
            self:scanModel(saved_gun)
        end

        self.is_refreshing = false
    end

    function ViewmodelWireframe:start()
        if self.active then return end
        self.active = true

        self.connection = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
            self:update()
        end))
    end

    function ViewmodelWireframe:stop()
        if not self.active then return end
        self.active = false

        if self.connection then
            self.connection:Disconnect()
            self.connection = nil
        end

        for part in next, self.active_parts do
            self:removeFromPart(part)
        end

        self.current_gun = nil
    end

    ViewmodelWireframe:init()
end

local ViewmodelMaterial = {}
do
    function ViewmodelMaterial:init()
        self.enabled = false
        self.selected_material = "Neon"
        self.use_custom_color = false
        self.material_color = Color3.new(1, 1, 1)
        self.active_parts = {}
        self.current_gun = nil
    end

    function ViewmodelMaterial:applyToPart(part)
        if not part:IsA("BasePart") then return end
        if self.active_parts[part] then return end

        self.active_parts[part] = {
            material = part.Material,
            color = part.Color
        }

        part.Material = Enum.Material[self.selected_material]

        if self.use_custom_color then
            part.Color = self.material_color
        end
    end

    function ViewmodelMaterial:removeFromPart(part)
        if not self.active_parts[part] then return end
        if not part or not part.Parent then
            self.active_parts[part] = nil
            return
        end

        part.Material = self.active_parts[part].material
        part.Color = self.active_parts[part].color
        self.active_parts[part] = nil
    end

    function ViewmodelMaterial:scanModel(model)
        for _, part in next, model:GetDescendants() do
            self:applyToPart(part)
        end
    end

    function ViewmodelMaterial:getGun()
        local prefix = LocalPlayer.Name .. " - "
        for _, model in next, FirstPerson:GetChildren() do
            if model.Name:sub(1, #prefix) == prefix then
                return model.ItemVisual
            end
        end
        return nil
    end

    function ViewmodelMaterial:update()
        if not self.enabled then return end

        local gun = self:getGun()
        if gun == self.current_gun then return end

        for part in next, self.active_parts do
            self:removeFromPart(part)
        end

        self.current_gun = gun
        if gun then
            self:scanModel(gun)
        end
    end

    function ViewmodelMaterial:refresh()
        if not self.enabled then return end

        for part, data in next, self.active_parts do
            if part and part.Parent then
                part.Material = Enum.Material[self.selected_material]
                if self.use_custom_color then
                    part.Color = self.material_color
                else
                    part.Color = data.color
                end
            end
        end
    end

    function ViewmodelMaterial:updateColors()
        if not self.enabled then return end

        for part, data in next, self.active_parts do
            if part and part.Parent then
                if self.use_custom_color then
                    part.Color = self.material_color
                else
                    part.Color = data.color
                end
            end
        end
    end

    function ViewmodelMaterial:start()
        if self.active then return end
        self.active = true

        self.connection = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
            self:update()
        end))
    end

    function ViewmodelMaterial:stop()
        if not self.active then return end
        self.active = false

        if self.connection then
            self.connection:Disconnect()
            self.connection = nil
        end

        for part in next, self.active_parts do
            self:removeFromPart(part)
        end

        self.current_gun = nil
    end

    ViewmodelMaterial:init()
end

local hit_effects = {}
            local DamageNumbers = {}

            function DamageNumbers:Anchor(hitpart)
                if not hitpart or not hitpart:IsDescendantOf(workspace) then
                    return
                end

                local part = Instance.new('Part')
                part.Size = Vector3.new(0.2, 0.2, 0.2)
                part.Anchored = true
                part.Transparency = 1
                part.CanCollide = false
                part.CanTouch = false
                part.CanQuery = false
                part.CastShadow = false
                part.Position = hitpart.Position
                part.Parent = workspace

                local billboard = Instance.new('BillboardGui')
                billboard.Size = UDim2.fromOffset(500, 500)
                billboard.AlwaysOnTop = true
                billboard.LightInfluence = 0
                billboard.Adornee = part
                billboard.Parent = part

                hit_effects:track(part, 2)

                return part, billboard
            end

            function DamageNumbers:Color(headshot)
                return getgenv().eteritum.custom_hiteffects.color
            end

            DamageNumbers["Phantom Forces"] = { }; do
                local PhantomForces = DamageNumbers["Phantom Forces"];

                PhantomForces.Font = Font.new('rbxasset://fonts/families/Zekton.json', Enum.FontWeight.Regular, Enum.FontStyle.Normal);
                PhantomForces.HeadshotFont = Font.new('rbxasset://fonts/families/Zekton.json', Enum.FontWeight.Regular, Enum.FontStyle.Italic);

                PhantomForces.TextSize = 24;
                PhantomForces.Thickness = 0.5;
                PhantomForces.GoldenAngle = 2.399963229728653;
                PhantomForces.Counter = 0;

                function PhantomForces:Clamp(amount)
                    if amount > 99 and amount < 100 then
                        return 99
                    elseif amount > 0 and amount < 1 then
                        return 1
                    end

                    return math.round(amount)
                end

                function PhantomForces:Label(parent, name, text, face, color, zindex)
                    local label = Instance.new('TextLabel')
                    label.Name = name
                    label.AnchorPoint = Vector2.new(0.5, 0.5)
                    label.Position = UDim2.fromScale(0.5, 0.5)
                    label.Size = UDim2.new(1, 0, 1, 0)
                    label.BackgroundTransparency = 1
                    label.ZIndex = zindex
                    label.Text = text
                    label.TextXAlignment = Enum.TextXAlignment.Center
                    label.TextYAlignment = Enum.TextYAlignment.Center
                    label.FontFace = face
                    label.TextSize = self.TextSize
                    label.TextColor3 = color
                    label.Parent = parent

                    local stroke = Instance.new('UIStroke')
                    stroke.Thickness = self.Thickness
                    stroke.Parent = label

                    return label
                end

                function PhantomForces:Effect(hitpart, amount, headshot)
                    amount = tonumber(amount) or 0
                    if amount <= 0 then
                        return
                    end

                    local part, billboard = DamageNumbers:Anchor(hitpart)
                    if not part then
                        return
                    end

                    local text = tostring(self:Clamp(amount))
                    local face = (headshot and self.HeadshotFont) or self.Font

                    local shadow = self:Label(billboard, 'TextDamageShadow', text, face, Color3.fromRGB(0, 0, 0), 0)
                    local label = self:Label(billboard, 'TextDamage', text, face, DamageNumbers:Color(headshot), 1)

                    shadow.Position = shadow.Position + UDim2.fromOffset(1, 1)

                    local angle = self.GoldenAngle * self.Counter
                    self.Counter = self.Counter + 1

                    local target = UDim2.new(0.5, math.cos(angle) * 32, 0.5, math.sin(angle) * -48 - 90)

                    label:TweenPosition(target, Enum.EasingDirection.Out, Enum.EasingStyle.Quint, 1, true)
                    shadow:TweenPosition(target + UDim2.fromOffset(1, 1), Enum.EasingDirection.Out, Enum.EasingStyle.Quint, 1, true)

                    task.delay(1, function()
                        for index = 1, 10 do
                            if not part.Parent then
                                return
                            end

                            label.TextTransparency = index / 10
                            shadow.TextTransparency = index / 10
                            task.wait(1 / 60)
                        end

                        part:Destroy()
                    end)
                end
            end

            do
function hit_effects:init()
    self.list = {}
    self.last_clone_model = nil;
    self.active = {};
    self.stopped = false;
    self.damage_index = 0;

    self.list['Blood'] = Instance.new('Attachment')
    local blood_effect = self.list['Blood']
    local blood_particles = Instance.new('ParticleEmitter')
    blood_particles.LightInfluence = 0.5
    blood_particles.Lifetime = NumberRange.new(1, 1)
    blood_particles.SpreadAngle = Vector2.new(360, -360)
    blood_particles.VelocitySpread = 360
    blood_particles.Squash = NumberSequence.new(1)
    blood_particles.Speed = NumberRange.new(20, 20)
    blood_particles.Brightness = 2.5
    blood_particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.1016692, 0.6508875, 0.6508875),
        NumberSequenceKeypoint.new(0.6494689, 1.4201183, 0.4127519),
        NumberSequenceKeypoint.new(1, 0)
    })
    blood_particles.Enabled = false
    blood_particles.Acceleration = Vector3.new(0, -66, 0)
    blood_particles.Rate = 100
    blood_particles.Texture = 'rbxassetid://8297030850'
    blood_particles.Rotation = NumberRange.new(-90, -90)
    blood_particles.Orientation = Enum.ParticleOrientation.VelocityParallel
    blood_particles.Parent = blood_effect

    self.list['Bubble'] = Instance.new('Attachment')
    local bubble_effect = self.list['Bubble']
    local bubble_particles = Instance.new('ParticleEmitter')
    bubble_particles.LightEmission = 1
    bubble_particles.LightInfluence = 0
    bubble_particles.Lifetime = NumberRange.new(0.5, 0.5)
    bubble_particles.SpreadAngle = Vector2.new(360, -360)
    bubble_particles.Speed = NumberRange.new(1.5, 1.5)
    bubble_particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 10)
    })
    bubble_particles.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.1, 0),
        NumberSequenceKeypoint.new(0.6, 0),
        NumberSequenceKeypoint.new(1, 1)
    })
    bubble_particles.Enabled = false
    bubble_particles.Rate = 0
    bubble_particles.Texture = 'rbxassetid://1084991215'
    bubble_particles.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
    bubble_particles.Parent = bubble_effect

    self.list['Explosion'] = Instance.new('Attachment')
    local explosion_effect = self.list['Explosion']
    local explosion_particles = Instance.new('ParticleEmitter')
    explosion_particles.Brightness = 1
    explosion_particles.LightEmission = 1
    explosion_particles.LightInfluence = 0
    explosion_particles.Lifetime = NumberRange.new(0.25, 0.25)
    explosion_particles.SpreadAngle = Vector2.new(360, -360)
    explosion_particles.Speed = NumberRange.new(15, 15)
    explosion_particles.Acceleration = Vector3.new(0, -50, 0)
    explosion_particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(1, 0)
    })
    explosion_particles.Squash = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 0)
    })
    explosion_particles.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.5, 0),
        NumberSequenceKeypoint.new(1, 1)
    })
    explosion_particles.Enabled = false
    explosion_particles.Rate = 1000
    explosion_particles.Texture = 'rbxassetid://7587238412'
    explosion_particles.Orientation = Enum.ParticleOrientation.VelocityParallel
    explosion_particles.EmissionDirection = Enum.NormalId.Top
    explosion_particles.LockedToPart = true
    explosion_particles.Parent = explosion_effect

    self.list['Cyclone'] = Instance.new('Attachment')
    local cyclone_effect = self.list['Cyclone']
    local cyclone_particles = Instance.new('ParticleEmitter')
    cyclone_particles.Brightness = 15
    cyclone_particles.LightEmission = 1
    cyclone_particles.LightInfluence = 0
    cyclone_particles.Lifetime = NumberRange.new(1, 2)
    cyclone_particles.Speed = NumberRange.new(0.01, 0.01)
    cyclone_particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 15),
        NumberSequenceKeypoint.new(0.101354, 12),
        NumberSequenceKeypoint.new(0.261354, 7.65),
        NumberSequenceKeypoint.new(0.461354, 4),
        NumberSequenceKeypoint.new(0.713354, 1.41667),
        NumberSequenceKeypoint.new(1, 0)
    })
    cyclone_particles.Squash = NumberSequence.new(0)
    cyclone_particles.Enabled = false
    cyclone_particles.Rate = 10
    cyclone_particles.Rotation = NumberRange.new(-180, 180)
    cyclone_particles.RotSpeed = NumberRange.new(150, 150)
    cyclone_particles.Texture = 'rbxassetid://14426232568'
    cyclone_particles.Orientation = Enum.ParticleOrientation.FacingCamera
    cyclone_particles.EmissionDirection = Enum.NormalId.Top
    cyclone_particles.LockedToPart = true
    cyclone_particles.ZOffset = -0.5
    cyclone_particles.Parent = cyclone_effect

    self.list['Dots'] = Instance.new('Attachment')
    local dots_effect = self.list['Dots']
    local dots_particles1 = Instance.new('ParticleEmitter')
    dots_particles1.Brightness = 50
    dots_particles1.LightEmission = 1
    dots_particles1.LightInfluence = 0
    dots_particles1.Lifetime = NumberRange.new(0.1, 1)
    dots_particles1.SpreadAngle = Vector2.new(360, -360)
    dots_particles1.Speed = NumberRange.new(1, 8)
    dots_particles1.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.1, 0.1),
        NumberSequenceKeypoint.new(1, 0.396667)
    })
    dots_particles1.Squash = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 0)
    })
    dots_particles1.Enabled = false
    dots_particles1.Rate = 40
    dots_particles1.RotSpeed = NumberRange.new(40, 40)
    dots_particles1.Texture = 'rbxassetid://14582794847'
    dots_particles1.Orientation = Enum.ParticleOrientation.FacingCamera
    dots_particles1.EmissionDirection = Enum.NormalId.Top
    dots_particles1.LockedToPart = true
    dots_particles1.ZOffset = 0.1
    dots_particles1.Parent = dots_effect
    local dots_particles2 = Instance.new('ParticleEmitter')
    dots_particles2.Brightness = 50
    dots_particles2.LightEmission = 1
    dots_particles2.LightInfluence = 0
    dots_particles2.Lifetime = NumberRange.new(0.1, 1)
    dots_particles2.SpreadAngle = Vector2.new(360, -360)
    dots_particles2.Speed = NumberRange.new(1, 30)
    dots_particles2.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(0.1, 0.1),
        NumberSequenceKeypoint.new(1, 0.626667)
    })
    dots_particles2.Squash = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0),
        NumberSequenceKeypoint.new(1, 0)
    })
    dots_particles2.Enabled = false
    dots_particles2.Rate = 20
    dots_particles2.RotSpeed = NumberRange.new(40, 40)
    dots_particles2.Texture = 'rbxassetid://14582794847'
    dots_particles2.Orientation = Enum.ParticleOrientation.FacingCamera
    dots_particles2.EmissionDirection = Enum.NormalId.Top
    dots_particles2.LockedToPart = true
    dots_particles2.ZOffset = 0.1
    dots_particles2.Parent = dots_effect

    self.list['Lightning'] = Instance.new('Attachment')
    local lightning_effect = self.list['Lightning']
    local lightning_particles = Instance.new('ParticleEmitter')
    lightning_particles.Brightness = 1
    lightning_particles.LightEmission = 1
    lightning_particles.LightInfluence = 0
    lightning_particles.Lifetime = NumberRange.new(0.15, 0.15)
    lightning_particles.Speed = NumberRange.new(0.01, 0.01)
    lightning_particles.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1.5),
        NumberSequenceKeypoint.new(1, 1.5)
    })
    lightning_particles.Squash = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.295081),
        NumberSequenceKeypoint.new(1, 0.295082)
    })
    lightning_particles.Enabled = false
    lightning_particles.Rate = 40
    lightning_particles.Rotation = NumberRange.new(-180, 180)
    lightning_particles.Texture = 'rbxassetid://12800314277'
    lightning_particles.Orientation = Enum.ParticleOrientation.FacingCamera
    lightning_particles.EmissionDirection = Enum.NormalId.Top
    lightning_particles.LockedToPart = true
    lightning_particles.ZOffset = 2
    lightning_particles.Parent = lightning_effect

    self.list['Slashes'] = 'slashes';
    self.list['Clone'] = 'clone';
    self.list['Phantom Forces'] = 'damage';
    self:update_elements();
end

function hit_effects:update_elements()
    self.elements = {};

    for effect_name in next, self.list do
        table.insert(self.elements, effect_name);
    end;

    table.sort(self.elements);
end;

function hit_effects:track(instance, lifetime)
    self.active[instance] = true;

    task.delay(lifetime, function()
        self.active[instance] = nil;
        instance:Destroy();
    end);
end;

function hit_effects:load_particles(roots)
    for _, root in next, roots do
        local particles = root.Name == 'particles' and root or root:FindFirstChild('particles', true);

        if particles then
            for _, source in next, particles:GetDescendants() do
                if source:IsA('BasePart') then
                    local template = source:Clone();
                    template.Transparency = 1;
                    template.CanCollide = false;
                    template.CanTouch = false;
                    template.CanQuery = false;
                    template.Anchored = true;
                    template.CastShadow = false;
                    template.Massless = true;

                    for _, descendant in next, template:GetDescendants() do
                        if descendant:IsA('ParticleEmitter') then
                            descendant.Enabled = false;

                            if source.Name == 'Blades' and descendant.Name == 'Charged' then
                                descendant.Name = 'MainEmitter';
                            end;
                        end;
                    end;

                    local previous = self.list[source.Name];

                    if typeof(previous) == 'Instance' then
                        previous:Destroy();
                    end;

                    self.list[source.Name] = template;
                end;
            end;
        end;
    end;

    self:update_elements();
end;

function hit_effects:play_particles(template, root, color)
    local effect = template:Clone();
    local lifetime = 0;
    local sequence = ColorSequence.new(color);

    if effect:IsA('BasePart') then
        effect.CFrame = CFrame.new(root.Position);
        effect.Parent = workspace;
    else
        effect.Parent = root;
    end;

    for _, particle in next, effect:GetDescendants() do
        if particle:IsA('ParticleEmitter') then
            local delay = math.max(particle:GetAttribute('EmitDelay') or 0, 0);
            local duration = math.max(particle:GetAttribute('EmitDuration') or 0, 0);
            local count = particle:GetAttribute('EmitCount') or math.max(1, math.floor(particle.Rate));
            particle.Color = sequence;
            particle.Enabled = false;
            particle.TimeScale = math.max(particle.TimeScale, 0.01);
            lifetime = math.max(lifetime, delay + duration + particle.Lifetime.Max / particle.TimeScale);

            local function emit()
                if self.stopped or not particle.Parent then
                    return;
                end;

                particle:Emit(count);

                if duration > 0 then
                    particle.Enabled = true;

                    task.delay(duration, function()
                        if particle.Parent then
                            particle.Enabled = false;
                        end;
                    end);
                end;
            end;

            if delay > 0 then
                task.delay(delay, emit);
            else
                emit();
            end;
        elseif particle:IsA('Beam') or particle:IsA('Trail') then
            particle.Color = sequence;
            lifetime = math.max(lifetime, 1);
        elseif particle:IsA('PointLight') then
            particle.Color = color;
        end;
    end;

    self:track(effect, math.max(lifetime, 0.1) + 0.1);
end;

function hit_effects:stop()
    self.stopped = true;

    for instance in next, self.active do
        instance:Destroy();
    end;

    table.clear(self.active);

    for _, template in next, self.list do
        if typeof(template) == 'Instance' then
            template:Destroy();
        end;
    end;
end;

function hit_effects:play(effect, root, color, damage, is_headshot)
    if self.stopped or not root then
        return;
    end;

    color = color or Color3.fromRGB(255, 0, 0);

    if effect == 'Phantom Forces' then
        DamageNumbers['Phantom Forces']:Effect(root, damage, is_headshot);
        return;
    end;

    if effect == "Slashes" then
        self:playSlashEffect(root)
        return
    end

    local effect_obj = self.list[effect]
    if not effect_obj then return end
    if typeof(effect_obj) ~= 'Instance' then
        return;
    end;

    self:play_particles(effect_obj, root, color);
end

function hit_effects:playSlashEffect(hitPart)
    if not hitPart or not hitPart:IsDescendantOf(workspace) then
        return
    end

    local slashBillboard = Instance.new("BillboardGui")
    slashBillboard.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    slashBillboard.Active = true
    slashBillboard.LightInfluence = 1
    slashBillboard.AlwaysOnTop = true
    slashBillboard.Size = UDim2.new(0, 250, 0, 250)
    slashBillboard.ClipsDescendants = true
    slashBillboard.Enabled = true

    local slashCanvas = Instance.new("CanvasGroup")
    slashCanvas.Size = UDim2.new(1, 0, 1, 0)
    slashCanvas.BorderColor3 = Color3.fromRGB(0, 0, 0)
    slashCanvas.BackgroundTransparency = 1
    slashCanvas.BorderSizePixel = 0
    slashCanvas.AnchorPoint = Vector2.new(0.5, 0.5)
    slashCanvas.Position = UDim2.fromScale(0.5, 0.5)
    slashCanvas.GroupTransparency = 1
    slashCanvas.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    slashCanvas.Parent = slashBillboard

    local anchorPart = Instance.new("Part", workspace)
    anchorPart.Anchored = true
    anchorPart.Transparency = 1
    anchorPart.CanCollide = false
    anchorPart.CanTouch = false
    anchorPart.CanQuery = false
    anchorPart.Position = hitPart.Position + Random.new():NextUnitVector() * 3
    slashBillboard.Adornee = anchorPart
    slashBillboard.Parent = anchorPart
    self:track(anchorPart, 2);

    local slashImages = {}
    local baseRotation = math.random(0, 360)
    local color = getgenv().eteritum.custom_hiteffects.color

    for imageIndex = 1, 3 do
        local slashImage = Instance.new("ImageLabel")
        slashImage.Size = UDim2.new(0, 30, 0, 30)
        slashImage.BorderColor3 = Color3.fromRGB(0, 0, 0)
        slashImage.BackgroundTransparency = 1
        slashImage.BorderSizePixel = 0
        slashImage.ImageColor3 = Color3.new(1, 1, 1)
        slashImage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        slashImage.Image = "rbxassetid://101352470463799"
        slashImage.AnchorPoint = Vector2.new(0.5, 0.5)
        slashImage.Rotation = baseRotation + imageIndex * 45
        slashImage.Parent = slashCanvas
        slashImage.Position = UDim2.new(0.5, math.random(-5, 5), 0.5, math.random(-5, 5))
        table.insert(slashImages, slashImage)

        TweenService:Create(slashImage, TweenInfo.new(1.5), {
            Rotation = slashImage.Rotation + math.random(-10, 10)
        }):Play()
    end

    task.spawn(function()
        local transparency = 1
        while transparency > 0 and anchorPart.Parent do
            transparency -= task.wait() * 10
            slashCanvas.GroupTransparency = transparency
        end
        for _, slashImage in next, slashImages do
            TweenService:Create(slashImage, TweenInfo.new(0.5), {
                ImageColor3 = color
            }):Play()
        end
        task.wait(0.5)
        transparency = 0
        while transparency < 1 and anchorPart.Parent do
            transparency += task.wait() * 3
            slashCanvas.GroupTransparency = transparency
        end
        anchorPart:Destroy()
    end)
end

function hit_effects:styleChamsPart(part, config)
    local material = config.material == "ForceField" and Enum.Material.ForceField or Enum.Material.Neon
    part.Material = material
    part.Color = getgenv().eteritum.custom_hiteffects.color
    part.Transparency = config.transparency
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Anchored = true
    part.CastShadow = false

    if part:IsA("MeshPart") then
        part.TextureID = ""
    end

    for _, descendant in next, part:GetDescendants() do
        if descendant:IsA("Decal") or descendant:IsA("Texture") then
            descendant:Destroy()
        elseif descendant:IsA("SpecialMesh") then
            descendant.TextureId = ""
        end
    end
end

function hit_effects:destroyCloneFade(model, config)
    if not model or not model.Parent then return end

    local children = model:GetChildren()
    local elapsed_time = 0
    local old_sizes = {}

    for _, child in next, children do
        if child:IsA("BasePart") then
            old_sizes[child] = child.Size
        end
    end

    local connection
    connection = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function(delta)
        if not model.Parent then
            connection:Disconnect()
            return
        end

        elapsed_time = elapsed_time + delta
        local alpha = math.clamp(elapsed_time / 0.15, 0, 1)
        local eased_alpha = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
        local transparency = config.transparency + (1 - config.transparency) * eased_alpha

        for _, child in next, children do
            if child:IsA("BasePart") and child.Parent then
                if child.Transparency ~= 1 then
                    child.Transparency = transparency
                end

                local old_size = old_sizes[child]
                if old_size then
                    child.Size = old_size + Vector3.new(1, 1, 1) * transparency
                end
            end
        end
    end))

    task.delay(0.25, function()
        if connection.Connected then
            connection:Disconnect()
        end
        if model.Parent then
            model:Destroy()
        end
        if self.last_clone_model == model then
            self.last_clone_model = nil
        end
    end)
end

function hit_effects:playClone(hit_part)
    if self.stopped then
        return;
    end;

    local config = getgenv().eteritum.custom_hiteffects.clone

    if self.last_clone_model and config.only_last then
        self.last_clone_model:Destroy()
    end

    self.last_clone_model = nil

    if not hit_part then return end

    local target_model = hit_part.Parent
    if not target_model or not target_model.Parent then return end

    local new_model = Instance.new("Model")
    new_model.Name = "\0"

    for _, target_child in next, target_model:GetChildren() do
        if target_child:IsA("Accessory") then
            local source_handle = target_child:FindFirstChildWhichIsA("MeshPart")
            if source_handle and source_handle.Transparency ~= 1 then
                local handle = source_handle:Clone()
                handle:ClearAllChildren()
                self:styleChamsPart(handle, config)
                handle.Parent = new_model
            end
        elseif target_child:IsA("MeshPart") then
            local part = target_child:Clone()
            part:ClearAllChildren()
            self:styleChamsPart(part, config)
            part.Parent = new_model
        end
    end

    if #new_model:GetChildren() == 0 then
        new_model:Destroy()
        return
    end

    self.last_clone_model = new_model
    new_model.Parent = target_model.Parent
    self:track(new_model, config.lifetime + 0.3);

    task.delay(config.lifetime, function()
        self:destroyCloneFade(new_model, config)
    end)
end

hit_effects:init()
            end

local local_fighter = FighterController.LocalFighter
if local_fighter then
    local replicate_from_server = local_fighter.ReplicateFromServer
    local_fighter.ReplicateFromServer = function(controller, _type, ...)
        if _type == 'DamageNumberEffect' then
            local hit_root, hit_damage, is_headshot = unpack({...})
            if not hit_root or not hit_damage then
                return replicate_from_server(controller, _type, ...)
            end

            local hit_character = hit_root.Parent
            if not hit_character or (hit_character and not hit_character:FindFirstChildOfClass('Humanoid')) then
                return replicate_from_server(controller, _type, ...)
            end

            if getgenv().eteritum.custom_hiteffects.enable then
                local selected_effects = getgenv().eteritum.custom_hiteffects.selected
                if type(selected_effects) == "table" then
                    for _, effect in next, selected_effects do
                        if effect == "Clone" then
                            hit_effects:playClone(hit_root)
                        else
                            hit_effects:play(effect, hit_root, getgenv().eteritum.custom_hiteffects.color, hit_damage, is_headshot)
                        end
                    end
                else
                    if selected_effects == "Clone" then
                        hit_effects:playClone(hit_root)
                    else
                        hit_effects:play(selected_effects, hit_root, getgenv().eteritum.custom_hiteffects.color, hit_damage, is_headshot)
                    end
                end
            end

            if getgenv().eteritum.hit_notify.enabled then
                local originallevel = getthreadidentity()
 
                local config = getgenv().eteritum.hit_notify
                local message = config.message
                message = message:gsub("{target}", hit_character.Name)
                message = message:gsub("{damage}", tostring(math.floor(hit_damage + 0.5)))
                message = message:gsub("{hitpart}", is_headshot and "头部" or "身体")
                setthreadidentity(7)
                Library:Toast(message, config.duration)
                setthreadidentity(originallevel)
            end
            if getgenv().eteritum.removal.ingame_damage_numbers then
                return
            end
        end
        return replicate_from_server(controller, _type, ...)
    end
end
local TracerEffect = require(LocalPlayer.PlayerScripts.Modules.TracerEffect)


local Data = [==[
PHJvYmxveCGJ/w0KGgoAAAgAAACvAwAAAAAAAAAAAABNRVRBJAAAACIAAAAAAAAA8BMBAAAAEgAAAEV4cGxpY2l0QXV0b0pvaW50cwQAAAB0cnVlU1NUUhEA
AAAcAAAAAAAAAFAAAAAAAQUACgIAUAAAAAAASU5TVBoBAABjBQAAAAAAAPAGAAAAAAoAAABBdHRhY2htZW50AFMBFQAPAgD//5MPqQL/QbAQAgwIVgIOCAgE
AgIA8gUCBgQEBgIEBAICBAQGDgQiBAQOBAEAEQYBADAICAIPAIAMAgIIBA4CAicAEQQHAAI0AAMCAAAHAAIGABACHgAAWQAADwABWgATBAgAAGYAEAZMAAFR
AAMCAAB/ABICFwAAMQACOwAARgAFBgAADQAAGQABBgAAFgABBgAQBokAARcAABEAABwAARcAAAcAAkQAAAIAACUAAQIAJQIGCwACAgABJAADBwABRgAApQAB
BgDQAgQUAgQECgIKAhYCCAEA8BQCFgIQAgYIAhYCFgIKAhICBgYIAhAOGgICChIUEAoGDAYGDklOU1SMAAAA5QEAAAAAAAD/AAEAAAAEAAAAQmVhbQB1AAEA
2QD7AA8CAFIIaQDxDCgCAnIGBggWBAgEoAYEBBgEHgQEDAYECAYGDgYA8AIKBgYSHhAQBB4QFBQIFAgGCBYAIQQKGQDQCAQGEgQGDAQIBgQGChQAMAYGAjkA
AAUAEAYiAAAUABAKMQDwAAYaBA4CAgICAiwCAgICAklOU1Q+AAAAkwAAAAAAAAD/AgIAAAAGAAAARm9sZGVyACAAAQBBAGUABgIA8BGsQhICAggOPBoGAhAI
WiZeJh7wDBgKIBgSEBgYDBQWWklOU1QgAAAAagEAAAAAAAD/AQMAAAAFAAAATW9kZWwAVgABAPIfAgEAPFACAgICAklOU1RoAAAAUQEAAAAAAABABAAAAAQA
f1BhcnQAUAABAL0fAtEADtDwCAQKCA4SCAgICAoEAQDwMAYIEAgIGg4aAgoECgQGBAQEBjIGBgYMBggaBgYe8AwYCiAYEhAYGAwUFloGBAQGDAQGBAYGBgYG
BgQECAQEBElOU1TfAAAAEAQAAAAAAAD/CwUAAAAPAAAAUGFydGljbGVFbWl0dGVyAP0AAQD//+j3AvICAgQECgIKAgIIAgIMAgIEAwAgBgQBAPADBgwCAgII
CAIgBAQiAgIKCAQCFgBACAQEAgEA8AMECAQEBAgGBgYCBAYGChgEDgYYACFIRCIAEQYGAEcIBAQKDADgBgYEBgQGCAQEgAKIAoJEAAACACEOAoUAAQIAJAoK
hwARChAAEAKfAAAFAAoQAAETAAISAAAxAAQdABESGgACAgDQCAICAhYEBAQCBgICAncA4AYEAgYGBgQEBgIEBAQESU5TVCIAAAAnAAAAAAAAAPYGBgAAAAoA
AABQb2ludExpZ2h0AAQAAQCAAQAAA/Q8RGJJTlNUHgAAAJAAAAAAAAAA7wcAAAADAAAAU2t5ACAAAQBPL64CAQAGUAICAgICUFJPUG4AAABEBgAAAAAAAPAN
AAAAABMAAABBdHRyaWJ1dGVzU2VyaWFsaXplARwADwIA2UAWAAAA9QAQDBABwHVyYUluc3RhbmNlAxUADwIAlg/GALMPAgABD9oArw/CAK8IAgAPzgD9DxAB
Bw8aADsIhAEPAgBsUAAAAAAAUFJPUCIcAACOLAAAAAAAAPABAAAAAAYAAABDRnJhbWUQAgEAUAAAAIC/GQBALr27swgAQAAAgD8GAEAuvbszCAAAIADwDwIA
TEd3P/P4f74VOYk9EoGEPsrabj/y+H++AGj2txAAACAA0QYCIgIVAg0CAgAqR3dEAEAQgoQ+QgADVABQgBCChL4OAAEgAAEFAAIlAAEVAAMlAAU1AAAgAHAi
Ag0CFQIGqQAOAgAAMwABAgBwAQCAv/QENQQAAVIAQPQENT8EAAAdAFAOAAEAQBYA8AG/2bPdvtez3T7Zs10/AACAdABhPwPKZgHaEAAgAEAGAfABP9ez3b7V
s90+2LNdPwEAgL4AgD/+/38z17NdIAACAgAPcAAJA6cA8BUApvNfv3nL9D7MGKC9PsbtPgsaSD9dLdW+2EYNvscTzb6e5GdRAKKAPwIA4CUBAAAyWwAAfAGh
YLMBAACyAABgMxAAwKeyXT8QAgC/HxAnMwgA8AGnsl2/ECT1sQEAIDMGAGSyoQFQAADAu7cuAPABejOQN4WKhL5p47u3CEZ3PwQAIVQFFADwBz4AWgZ/Px79
CzYwl7I9MJeyvVOTRzgUAEAAAAu2RgCQBJRHOAAA6Ls3SgDwAbZ9kDeKioS+ejW8NwdGd78EACG+GBQAHz6UABPwBc60XT8rA7q2q/z/Pqv8/75Qjq23FABA
AAC6Nm8A8ACHjq23ALL6/z6VRCYyYLUZAAACAOCAPwX8P7JgtV2/Cvi/MSAAAW8AgA8CAL8PAgCzCAB0qLJdv6eyXbACACgBYL8A/0+cOD4AwIKCb7iHioS+
IyOcOP8AAAQAIXD3FAACuQAAQgAPSgAKQACYnLhKAPABkzJwuIaKhL7Oipy4CUZ3vwQAIfZUFADwBz4AWwZ/P/C1CzYul7I9Lpeyvf4XSDgUADEAAAxNAfAK
zBdIOADQtF0/peG1Nqf8/z6n/P++YMSrNxQAMQAAuiUAwMJ9qzcAr/r/vvYgk/MAAJkCANEBQD8E/D8TAVC/uXL7sSAAMgAAEN4AwHZ8bziJioS+pw+cOJMB
AAQAIWB9FAAC3gAAIwJAsZDKswgAACsClFjAdrIAAKCzAigBMQAAvOEBwChtkLeIioS+sSu8NyQBAAQAITU0FAAPSgAU8AVZBn8/WTgPtjaXsj02l7K9fbtH
uBQAMQAACOEB8AqJwEe4AM+0XT8Apbu2qvz/Pqr8/749w6y3FAAxAQC3JQBQ4xKttwBuAQ8JAw4ANAIDJQAQsikCADUAACYDAj4DAS4DM78AqOEB8AVIJKMz
DgIAv6myXb/HHTUzAABAMwcBALwDAOQCAS4DB+QCULcHRnc/BAAF5AIPSgASAD8DRBCHCLZTA0DfnEe4FAAxAIAO3gBAs5hHuJ0DAXIBB50DAHIBVb8IRne/
nQPwBc60XT9Pmbs2qfz/Pqn8/74rPqw3FAAxAAC2KwIxLJ6sKwITPisCUL8AAIAyAwESBC4DEz8rAkI+AABgvwJAzHlwOAkDQLWenLjdAQAEADBX1m8UAAbh
AfII5yMLtBECAL+msl2/i/VDswMAwLMBAOBTAwDKAPEAhcUPti+Xsj0vl7K9UiBI3gATAeEBUMElSLgApQDidBi6tqz8/z6s/P++hhfnAzEBALkDASFQKuEB
EbxyAQd1AgCgBAEDAQ11Ag+UAApDsvr/vjEEAMwCATsCEgUuAxM/MQQRvgYCAP4BQNxFiTHvAwAJAzDY2Y7RBkCzAACABABCvwD/P+oEQGBvkDcoASYi/JcB
MC56jxQAET6/AkToS7g2vwJAFxCsN78CMQCAuJcBQZoMrDdZBeMBRAu2NJeyPTSXsr2fxgYCIQAMAwFPHMZHuJQAFBIv5wNA5WtvuJ0DgO0PnDgJRnc/BAAh
eL8UAFA+AKZXYw4DQABkYuuhBgEDAQAFADBkYuvWBgIgAAA/BwAcAAR0BwArAgAGAAhfB3gCCQoCAgkKsAcBQQAPLAABASsAHwIsABc/AgoJWAASfwIKCQIK
AgmIABcPhAAVDygAFVEKAhQAsDgDKAAAhgYAUgEAhgYAGAADIAACOQUh3T8lBTG+8v8wAgFkBxLvFAAGNgREFrLdsnoCMAsDgN8HULMAQBGrxQQBFwY15WO6
FAVCMbistxcGEbgwAkEv4ay3YQY17ZEPWwRCe/tHuGEGAl4FMsgASFUCAGcAD28ACge5ABA3VQIDuQABfQMS7xQAED4DAQH8AQsDAQATAQBCAAIgAADsAzXm
D7m5ACL5JOwDBNMHQeQUrbcOA+Lgkwm2MZeyPTGXsr0OATYEIgAAFAUj9/0OAwO5ABAyCAADKAEA2QVRMwBAESsoAQ+5ABIHJQAB0AYD3gAPlwEGD28ABhUC
SwAS5hUBIr774gEBKQES7BQAAjoFALIAABgCAAgAALoAACwCABAAAgIAAxsHNW/UC70BI+P/GwchwAviASDy/xgGA1ECE+a6AANvAAG6ABLsFAAPbwAUAJgB
Jr9amAEjYQWYARKAhAVC4wKtt8IBB9IBBOYDBPIBAQICAGICD3YCDgCsAg/AAg4ETQES3TkBBC8DAU0BBXYCBGUHD8ACFQ/iARIPeQMHA8gDBdUCDwMBAAKK
Bw/lAn0HKAEPwAIGBVACD6EECREUsAcPLAIOAMcJD8ACGQFYBAPAAgHiAQ8vAxsELAIPCgMv8RRel2G/o6zQvpA4db7u0G6+4MNQP7maB7/zhdI+/WXSvvJM
UCUA0D/t0G6+9IXSvqOs0D4lAPAAAGbSPo44dT66mge/8kxQYQeQgD/+//8k/v9/lgQA4wMAFQBAMv7/f84FAacLAVQDsFARgbNhtV2///+vWQjRPwy2vbJh
tV0/braAM1QDIv0f6APAGBGRt4KKhL5R0rw30QcABAAwriiQFAACnQ3iB/AHtimXsj0pl7K9R0Q2BTH+/w8yBPACpT5IuACqsl0/CwIAvxADwDIIAHCqsl2/
AEYm2AgAww4AfwBRvwD9f7tsCUA2I5C32AghIcMMDgGXATC1y48UAB8+SgAT0NG0XT/N87u2pvz/Pqa/DDBlrbcUACL9/7wLISip2wkBewIAAgAQgAUAADgB
AscMAAIAEIAoATO/AKmRCTVqs2nCDTCmcNbBClGzDgnAMZcLIv8vJQoxzfmP6ANAsci7t3QNAAQAIW6AdQcG7wUhhPHKAEW+Q7S7TQEhOFTyAB8+bwATADUF
Nbkcus0GQGDZrLcUACIAgIYHMgb1rM0G4qPADLYsl7I9LJeyvfAelwEiAADJBfAFKiBIuACu+v8+h2m3MmG1Xb/+///zAFA/svr/MQYCQLK2vTIgADIA/z/b
CVBnPG+4iqAOJf2boA4hrOoUAAIGAuLyQxO2K5eyPSuXsr0FwUoKMf//AwYC8AKxy0e4AKuyXT8MAgC/YNvuswgAcKuyXb+ksZ3+AWCz////MwJyASL//94K
Idue/g8xvrJb5w0BBgIhWScUAB8+SgATAO4F8AHBcrU2ovz/PqL8/75fVKw3FAAx/X+7AwtEmeyrNx4DAAIACAYCACoDABwAARMBMgD/LwkDB+EBBbwBBeEB
AHUMNbZ2CnUMJIvrAwECTQtFxulHuBIQRG9qADSFB5HqkgG0//8vNAPrDQNnCeLjq7g2qPz/Pqj8/76pObkABbwLPzysN0oAEwS/DAd1AgWaAgV1AgBdBgMM
BEA///+vQw0ADAQBFgIDDARCPgD9H+QCBwwEBUoABQwEBO4FQMvvCTPeAADFDrLEwwK0/3++MwIAwOEBIv1/4QEH5wMAvwwBPggF5wMAqwxENP21toEQQNC3
rLcUADH9zrtQAiMFVGoK4sEPCbY1l7I9NZeyvbSiagox/v8NJQAnQp+xCQ+UAAoC/AMBAgAPBgIHQ676/74uAwBhBQAEBFA/svr/sT4DAy4DEb54DTWIyLK8
ATHw7Kt4DTH//7x1AjK/Pat4DSZ8xS4DIoMdnQMELgMniigjC0DMRTW0TQEAsAmwrw6MM/7/P7Qs+e9/AEK/AP6PNA8xAt1v8xEhaV80DwEuAzCkW3AUAAaX
AQ9KAAoi//9+BQd4AwDqDgGXAQV4A/CDgLzkvnBVzT6Mu0w/bDD5PnjnWz/TsSK+ZS1Av5nxoj7GNRS/ACQuQD8CL/k+g7vkvvzvor6y51s/wFXNPj41FD+Q
tSK+vrtMPwCkn+y+8cm0vnY/UL84dda+bjxlP+VWGr7HGUg/T8qKPjrOD78A4RwovxocIj+gtdG+d4Ybv4IXRL8YQVe+tsnkvnfm4j22QWPbBqKAP/r/f7L+
/3+z5AYByAUQM/8UAzQPET/FDoANAgC/DQIAsggAdKiyXb+osl0hBwJNATEAAL2BBvABKW2Qt4SKhL71bby3CkZ3vwQAMHwrkRQAAk0BAEIAD0oACiL/vzEE
QPeqkLc0BSEZmcUEAU0BIajdFAARPk4N4iiuuLal/P8+pfz/vqd6Tg0i///IBSMsdcgF8QCG3g82LZeyPS2Xsr0tMkj8FDH//wdQAkCtN0g4qQQTvwMBAPcA
ArUEIACADwEBXQUBVgQxAAC9zhEH3gBQNwpGdz8EAA3eAEA3s12z5gAAwgMwEgEAVgBCs/8/kN8MIv+/DAQH3gAAKwIBdQIF3gAADAQAQgAPSgAKADQF5Fkg
DrYhl7I9IZeyvaBiCQMRCcIDMoNlSIoTNWG/to0UJGEkUwMRtwMBQOgOqzfRCFA+JJFosxUMMv7/v8UEIXA7jRQwRJGa0QgGXwc1iHucXxHBPhwuswAA0DIB
AA0zzgci/ndTA0CaS3C4BgImnI5TAyGoEBQAD0oAFADeAEQIMQs2hxIjTCC8ARKPaxVyWB9IOAD9f00BoSF7kDeGioS+UlpNAQErAiE4rBQAAg8FRH2duLYS
BiJuxw8FIv+nKA0ylLWsKA0DAwFAv/7/v/oBAAMBAaAVAwMBAmISAJcBMfRulgkDAOEBsNq1UTP9/ymzAQAQNQACuQA1O4QMzgcjJy2XARJPPQgj/y1NDURl
W7Y2ZQkiGh2mBiL/RyQWctDZqzcA/hs9CDHeeW9NATWAEZw9CCE5lRQABisCD5QACiL9f1MDBygBADcGAXUCBSgBgLT6/75Z/U8zBgIxAACgBgIwYrVdAwFQ
v5xseTMgAAF4AzV4ELYeCiSpWHgDAuAXRQcErLdiCESPAqAyrAgzq48KsgoQIJcWM78A/rsXQChUbzi+GCG/DN4AAZQAMHADcBQABqwID0oACgArAuLRng02
JZeyPSWXsr0fBisCQP7/Cba+AyCnCCsCIb+6wgNA8X+Qt28AJv7qQwowP/qOFAABAwETPgMBEL85FgAPBTBitV0JAxM/AwECRguACgIAv2hGJjOQCwAGArKZ
AcCy/v8/MwDgVu4RAJQARNi3BbaUABWVpgYREZ0DUAAVSLgAVwvwAUJHuzaj/P8+o/z/vqbaqzcUADH9f7W5AHK8Paw3AP/fUwNAildwOOQCIUuvmRgBHhQh
etYUAA+UABQx/b+6owUHAwEFhwgEAwFQFAAkTCsYBkAAvj4++AQAIAUEEAABCAAAIAA/AhQCAQAIADMAFL9LHAJjHAUuDAMCAD2APxdBAAMbAFB9fgAAAAQA
IQCATwgSfg0A8AgAAAB6AAB5AAAAe3ttAGx8ewB/AH9/fxkA8AZxAACBe4B8fHyAgHuBfYF9fYF7fIACACB7ewcAJHyADwAggH0CAFAAfW1tbVsAAQQAg2xs
bIBtbW2BdQBUf2xsbIEUAAAMAABhADAAfYFYABBwBQAxfYEAYwABBwAxgX2BFQAwgX0AGgBifYGBfHt7CQAQexEAJIF9DgAxfX2BDgAALAAhgXunAJCBfYF/
cQB5f3sCABF5BgARfw4AAwcAQH97eX8GABF7FQBRf3sAAH4XAQ8CAAkAIAEBJQEPAgAU8AS4AADrAAAAR0cAAABcRwCAABsgFgEAAgDwAwwe6eXl5enpHhIO
Eg4OEh21pQIA8AOcHqzmrOXmrB20lLSUtZQe1w4CALIAIoCAgHsAAADMANYcQPkAAAC3DQCQAPACDQAAAKAAAADSAAAAKwAAAIdeAIAA6s7O6c7q8AUA8QHp
zgDqzunqzs4A6c7qzurOFQAwzuoAFADwFerOviEWQy4uCi8KCkM3Ozs3NztDV1ckVyQkQzw8HR0dPEMvMQIAQERDZFgCAOAiP8AAp0A7QDpAOqc7EwIAIaYx
AQAwpg4xAgCgpwICFgIWFqcLFgIAQQAA6uqOAA8CAAgQERwAAQUADwIAEwCQHJAAAACsrAAAACoFACRSATkA8CuWFCRISEIqJADotOvTtOjwlDO4M3gzsBQV
RhH0RhXw9Ef0RwBKAM+V0G/QhwC3AAAA1wAAAIYAAABTvxLzBQAAAJQAAADlAAAAkAAAAJoAAAALHAARCGIA8XsBe3vtex4Ae+57HP57AB978QB7ewDxex57
AXsAe/J7InsEAHvxH3sAe8yk0szly+sT6+vMOuLWPDrNYLq6ffJ9gMwFBTI0NCLMHyQSJBIlVGDBAsMewSPpFwAA4DUYNNA00ODQONAsiDigx4LIfHzHoHwA
fCh8RIAcHMwdrMyA6GjkaORoAAAdIACPAA8CAB0BJwEGBQACCwABAgARSAYAARMAIQEBJAAArwMBAgARMRgBcKBgAFAAUAADAIDAAEAAQAAA4IUBEODkAwAC
ABHAAgABUgAAygEAPwFA0AEBAesCAGYAAAgAgKEAAABBAQEBIAAATwERwF8AMACgoLwCAwUAYgCoAACoqA8ABAIAARQAMQCogEoAoBAA8PAB8AAAoPBsAMEw
AJBwAQAAkAgIAAGgAKLgAQGgAHAAoADBdgAAAgAAfgAAAgAQIGgAEyCsAAP7BCIAQLgAAE0ADwIAG5CAgH+AgICAfn8mBSAAfzsEBAsAEYADAAPvBKB+fn2A
gH5+gH9/IQDwCYCAgIIAgIJ9gHp6eoCAfYB7gHt7gH15fwIAg359fXp9enp9DwAwfXx7AgAygn0AjQEAyQAwggAAawAAegEBDAAApQEAagAACAAABAAAJACQ
fX1tf39tfwB9BQDxAW1/fQB/bW1/f31tfwB/bX8VAFB/bX1/bQ4AwIGBf356en96f39+gJAAgHp+e3t+e35+FQBgf396fnqAAgAgfn6nAJCAe4GBb3N8fnkC
ABJ8AgABDgAxeX58DQCweXx9fXd9d3d8fncCAFB/g4ODfSEBMYCAACkBQICAgH8eBhB+DgABAgBgfoKAfHyAyAACAgCCgLT/f4CygN0OAAkCAEBggACBCQHw
AAAeAAAA6+sUfmDr63OAGfIA8yWAqMEdAIAviA+5ubkPD4gvIS8hIS+IEY4PjhCOGoj4u/i6u/iICw8LDwoPiPQg8yDzIJQaQAURpcoiswAAgwAAAKQAAABr
yiMhcgDaAgDtAiAA8FQFgFKgICBQIABSBQDxAaAgUgAgUKAgIFJQIAAgoCAVAFAgoFIgUA4A8BOleXiypaVppWlpsmVLS2VlS7J3d5p3mpqySkqTk5NKsqV7
AgBAs7LJeAIAcCkJvhwLfkQCADALRygCAPY3C14CXgMDXguoAqgDqAMLiIgJiAgKCwQRBBEEEjXW29tSgMCAYICkAABzgIABgLCAh6mA0oAXgIyAiYCPuTqA
CSW34uKXJTwBY3H//wCCANMhDAIAIEdwEgDguAAAAIWFerj7hYUzAJkSAPAxACPzHwAApHfXWFhY49dXsxq8UBqzQ/i3uKTIpOZ3QOCfjOBAQ7BIsEhgVlc8
sNIM0oBnRAAAADQAAADmAAAAw+sGoQAAAMkAAADyAADUGfAKZAAAAB0AAAC2AAAAqwAAAJs4ALS0AMMAOAUAMAC0ODUAQLS0OAAPABG0FQAQtBwA8FUAwwC0
fMGBRTA4KQgSEkXtUEj57SBEUFB3iEEqRSAg++LiAEXAU6BToGDlRFJwYsBSYPKXAACCSOA8wDzAglBwUMQQcHBl8GtQUGVwTvA2EDYATMrKANyAgEwmwCTA
JMAqV6CgoQ4QuoAAEDO7APMIngCWNAApAIAAiQDUACKnOQDPMiOtrSNyEwAqBJLU9PsBzAHgAQACAAATAAQCAEABAK2oJQAQUe4AkB3hUS0dHTUBoLkEcQFY
UYQAASS6A0IggIDgQgUBBgURwNoEAXcFYkABQAEAgE4AEPjRAxGVowQzAAB1CABQiQAAAGNIBYMAAAAhAAAA6bwFAP4HkKTwAWY2AUoA8AUA8QEBZvAASgEB
ZjbwATYASgFmFQBQZgHwNgEOAKGeQUEAAQGAAcDAhQAg4AC7AACtBfEBAQHAQEABAABgAGAAIIAAoDUFEC6KAAMCAAX0ABGAEQAEDwABwAAAZQXxHYAA6DQX
F/gBAAFoAW4AATUBAZQByAH6YAGYAYgBCgHYAUjagAFE5MYhIcbkQgAHAgBRfQCAfoAEAACRBAALAAEvAdAAewBiAAB4AAAAeHh4BQAUAJcKAAIA8QGAe355
eXl+fnt9eH14eH17oAQwfnt7lARBeXx7eQIAMHt7eAIAUACBbm5ucAQABAAADABAgW9vb90AAAgAgIJvb2+Ab29vHAAAVAXwGn9vb28AcG9tbXFtb3BtcW1t
bm0AbwBxbwAAcHFtbm1ubXBscWxvbG8AFADQbwB+gH58eHh8eHx8fBQFsH55fHd3fHd8fHx5fwBAeXx4fgIAQHx8encCAHCBfW9veHt2AgAweHZ5AgAweHx3
MgAweHl3AgCAeHt7dXt1dXgGAGB7dQAAbm7sAA8CAAkAIAEBJQEJAgAZCQ4ABgIAAAYJEACTChBHmQoABAA0ADA3HwDwA8MATNfX1kxMAELcQtrcQgALHQIA
8QdxAMPWw9bWwwAHIAcgBiAA18zXy9fPbApTBwAAABSnBhEXsQEwAADeGANDgICA0YYAE60YABAA+gIQUMQGEBgaBgPYAiMAMO0BMDgAYBUAAPQC8BQAsD/3
b+XvfvB+fm+ojo6oqI5vjY0skS0sb46OiomJjG/NQQIA8AdwbzKJMowykim14AASWedZ7FnsEty4AgD0DRMhWiFjYyETG1AbWRtVEx8fZx9nWBPHSsdKx17B
Ag8CAAkQ/B0AAQUACAIAALsIDwIAARCu2QAAiAMwoKCgBQAAJAAQbQUAAAIA8CIOgAHg4MAMAYg4AEyAADiQwEfoMHAw4ICgoGSAoKCQqGyobDguiHCAgMCA
wAAZAAAAmgWAZwAAAPgAAABfHgCoCiJlADoB750AAAATAAAAXwAAAEYAAQAa8DtHw2kouAhzmElJKAygoBAMEDaAgOhACNAoYGCIqKjgKOBNsE2wToQ2sEDY
gLAAMBkAAODOgNjA2MDgAKgASMCoUASABICABFBAgCIEk8AICAAQAADAcL0BDwIAKAFIBQACAAUJAABAAg6XCRWBIAAjoAEBAAErAACQKkMA4ADgFAASAZkE
BB0AAWwKAIAKE/A8BQBgAgAQAABJCxMxFAAACgUADQQB2gQDZwABSAAFhgALVQACAgAwAaCB6QoDJwAAzAUAfwAQAXsAAAUAAQsAEAH4CgECACEhgAcACAIA
A0cABQcABDQAAD4AAJgFAhkADwIABgEhAKABAAAAAAAAAAAAUFJPUC0AAACtCgAAAAAAAPAGAAAAAAwAAABDYXBhYmlsaXRpZXMhFQAPAgD/////////////
hlAAAAAAAFBST1ArAAAAbwEAAAAAAADwDQAAAAATAAAARGVmaW5lc0NhcGFiaWxpdGllcwIcAA8CAP84UAAAAAAAUFJPULQEAAAPDAAAAAAAAPAJAAAAAAQA
AABOYW1lAQcAAABHbG93aW5nFACQTWFpbgEAAABUBQDwFEIJAAAAQ2VsZXN0aWFsCAAAAFJpZ2h0QXR0BQAAAEZsYW1lNABASGFsbxEA8QNCZWFtMQoAAABB
dHRhY2htZW4oAAAXAB8zFwADHzIXAAMaNBcAEQaGAEBudGVygwCATGVmdFdpbmecAAGPAAANAAR/AA9oAAQLUQAELgAPfwAED8QAAFBGbG9vcuwAQEJpdHM/
AFBUaXRsZY8AgFN0YXJzIFVwswACDABARG93bp0AkFBhcnRpY2xlczgAABsAAC8AEExBAQNsAQB3ARADSQHwAm9nCwAAAEVsZWN0cmljaXR5YgAANwEQc1YA
Bk4BAy0ACgcAAV4AMXBpbiYBWmlyY2xlIAAVDT4BcCBNaWRkbGWcAABFAUEgU2lkwwCAVG9wIEJhY2uFAAFSAWAgRnJvbnR8AAEoAAUOAAIdAAA3AAArAFJI
ZWFkIJgBAFMAkEJsYWNraG9sZYkAsXF1YXNhcgIAAAB1GgEGxAAArwBAcmluZw0BQFR3aWwQAfAJFAAAAGZsb2F0aW5nX2Zsb3dlcl9sZWZ0nAICDwAQMUsA
IDJhBgASMQYAEWMMABBiBgASMgYAH2MvAAgCIwARMSkAAjsADS8AAh0AAykAAWQAA3AAAy8AAA8BBscAD2wADwE3AANVAA1sAA9gAAAAygADLwAcYl4AArgA
AQYAAykAAV4AA6EAEGGOAWBTcGhlcmVnAhBzuwMaYq8ADw4ACQAvAB9hIQAJChwAAC8AD14A/wgPSQFLD3gBHA8vABgAtQMCawMLfAICbwMCagIJfAIBjgId
MasCAZkCA2MDAyMAAdoCA/ICDF4AASMAA3UDAjsAAykAADUADqQDASMAA4cACDsAAzUAC14AAykAAjUAAS8AAo0AAl4AHzEvAAkDKQACNQADXgAfFacEABBy
wAQAPQFqYm90dG9tKwMLYAACSwEOHAECjwAN7QACFwACiQACOwACKAEE1gAPXgArAlIACI0AAlgABHYADF4AAQoBAx0AAhABAVcBBEEAABYED1ABCQK7AALN
AARGAA9QAQFac21hbGxQAQJaAU9iZWFtZQACAZkAClkAAjwCAAYADyYBBAOCAAE7AAOaAAHOAA+EAQoIKQAEZAALJgEIIwADgQACLAEBBgANVQECIwAPjQAF
DqACAbAAA3IBAbAAA4cAA14ABjcBAGUHADEBAAMBETAeACowZ5sCAGIIVVdoaXJsCQAANABKVm9pZCgAABYATldpcmUWADFDb3JqCDZmb2d5AAYKAABYAFVR
dWFrZQkAABwAAqYGAFUAIm1hswhqU3BpcmFsXwAAKgBgR3JvdW5kYAFhVG9ybmFkYgoBUQAAFABrR2VuZXNpHwkANwB1QnViYmxlDAoAUSBTcGVjgglQTW9v
bg6dCjZ1cmHIBwCLADFNaXOpClBhc2RzZBEAE2PbADBhc2RUAGBBdXJvcmEKAAKVAACtAACeCRAgbgcBJwkGUAAA1wgBHAA4RW5kDAAAowehQmFzZSBTd2ly
bGUBAScAD0MAAABfAAZRAA8OAEpQaG1lbnRQUk9QMwAAAK4KAAAAAAAA8AcAAAAADQAAAFNvdXJjZUFzc2V0SWQbFgAPAgD///////////83HwEBAP87UAEB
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
dXJhHQCQY2VsZXN0aWFsdgBQZmxhbWUJAFBhbmdlbC8AQHdpbmQnAJBzdGFybGlnaHRyAGByaWJib24XAJBibGFja2hvbGV0ADF0d2kjAABBAEF3aGlyQQBC
dm9pZEkAkHJlAwAAAHplbiAAQXF1YWu+AFNzcGhlcgoAQGlyYWzpAHB0b3JuYWRvCwBwZ2VuZXNpc3YAYGJ1YmJsZUwAQW1vb24IACFpc5AAQmF1cm/OAJBw
YXJ0aWNsZXNQUk9QRQAAABYBAAAAAAAA/wgCAAAADQAAAFNvdXJjZUFzc2V0SWQbAAEAQR+sVQAMHwogAAwfvSAADB9gIAAMFuEgAB8BAQABsKQBAQEBAQEB
AQEBUFJPUBgAAACNAAAAAAAAAO8CAAAABAAAAFRhZ3MBAAEAZ1AAAAAAAFBST1ApAAAAdAEAAAAAAAD/DgMAAAATAAAAQXR0cmlidXRlc1NlcmlhbGl6ZQEA
AQD/QFAAAAAAAFBST1AjAAAAxQIAAAAAAAD/BwMAAAAMAAAAQ2FwYWJpbGl0aWVzIQABAP//mVAAAAAAAFBST1AoAAAAcgAAAAAAAAD/DgMAAAATAAAARGVm
aW5lc0NhcGFiaWxpdGllcwIAAQA9UAAAAAAAUFJPUCMAAABuAQAAAAAAAP8IAwAAAA0AAABMZXZlbE9mRGV0YWlsEgABAP9AUAAAAAAAUFJPUCwAAAB2BAAA
AAAAAP8KAwAAAA8AAABNb2RlbE1lc2hDRnJhbWUQAgEAQh8AAQD////yUAAAAAAAUFJPUCMAAABuAQAAAAAAAP8IAwAAAA0AAABNb2RlbE1lc2hEYXRhHAAB
AP9AUAAAAAAAUFJPUCUAAAAeBAAAAAAAAP8IAwAAAA0AAABNb2RlbE1lc2hTaXplDgABAP////JQAAAAAABQUk9QKAAAAHMBAAAAAAAA8AcDAAAAEgAAAE1v
ZGVsU3RyZWFtaW5nDgAAFgAPAgD/PlAAAAAAAFBST1BcAAAAeAQAAAAAAAD0HgMAAAAEAAAATmFtZQEFAAAATW9kZWwMAAAAU2VsZiBFZmZlY3RzCwAAAEhp
dA8AtA8AAABXZWF0aGVyEwAQCDIAv2t5Ym94ZXMAAAAAQgD/////DFBzAAAAAFBST1AoAAAAcgAAAAAAAAD/DgMAAAATAAAATmVlZHNQaXZvdE1pZ3JhdGlv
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
OkxlZyEAP0xlZ1gAJA1IAAxpAA/EAAEPFAAVBN4ACmUAOkFyba0ACXMADf0AD4QABAk1AA8kAAQKeAAPJQEWDFsACkcADb8AFAmsAR8gPwEABAMBDzMBAQlo
AA34AA1oAA9LAAkPXwABDxQA/wbwCQgAAABTdW4gUmF5cwcAAABUb3JuYWRvBRcAQHRhcnNoAeBEb3RzBgAAAEJsYWRlczIAgEVtaXNzaW9uFgBgUGxhc21h
KABAUmluZwgAQUF1cmEaAEJldGFsVgBgaHVuZGVyFQBgUmlwcGxlJwBAV2luZBIA8AlQb3J0YWwOAAAARmlsbGVkICBDaXJjbGVLAhBM9wNAbmluZykAYFNw
aXJhbKYAcEN5Y2xvbmWLAPAPQ29uZmV0dGkLAAAARWxlY3RyaWNpdHkDAAAAWmFwUFJPUFoAAAAkBAAAAAAAAP8GBAAAAAsAAABQaXZvdE9mZnNldBACAQA8
HwABAP85E4FMAQQIAAUKAAYRAA8CABoTIC4ABAgABQoABhEADwIAahMBfgAECAAFCgAGEQAPAgD/SlAAAAAAAFBST1AiAAAAVAEAAAAAAADwBAQAAAALAAAA
UmVmbGVjdGFuY2UTAA8CAP8mUAAAAAAAUFJPUH8AAABUAQAAAAAAAPAMBAAAAAsAAABSaWdodFBhcmFtQQR+fn4AAAB+AQADBgAADgABAwAAAgAAHwACBAAQ
ABoAACsAAQYAAAIAADQADQIAABkADwIAiTIBAQEGADABAQAFAAIOAAEDAAACAAARAAIEABAAGgAAKwABBgAAAgABLwAHAgBQAQEBAQFQUk9QUQAAAFQBAAAA
AAAA8AwEAAAACwAAAFJpZ2h0UGFyYW1CBH5+fgAAAH4BAAMGAAAOAAEDAAACAAAfAAIEABAAGgAAKwABBgAAAgAANAANAgAAGQAPAgDUUAAAAAAAUFJPUD4A
AABVAQAAAAAAAP8HBAAAAAwAAABSaWdodFN1cmZhY2USAAEA4REC9QACBgABAgADCwABBwABBQAABwADCQAPAgAGUAAAAAAAUFJPUCcAAABaAQAAAAAAAP8M
BAAAABEAAABSaWdodFN1cmZhY2VJbnB1dBIAAQD/KFAAAAAAAFBST1AiAAAAVQEAAAAAAAD/BwQAAAAMAAAAUm9vdFByaW9yaXR5AwABAP8oUAAAAAAAUFJP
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
gH+BgYKCgGEAARIAABUAQH+Df4EhAEB/f3+AKwAhf4IGADSBgYEIACGBgSoAASMACQIA8QaCgn+EhICCgoB/f4F/gIGBgH+AgoFBACCCAAEAMEBAgAcADwIA
A07PAACAHwDyCehAM0AAmZlmQAUeQDweHh5AQAAeHpmAmQEAD0oAAw8CAAEIWgBAgACAgAQAYABAQEBAAAIAAM0AAAIAUwAAawBAiAAAMgAwgIBAFwAggAAW
AIEAAABAwMDAwAoADgIAgEDgAJCQAEBAJwAgAIAIAGGA4EAAAOADAA8CAA0fXCEAAkD1ADMA/QDyAAAeuAB6uLi4AAAAuLiZAPwAH5kzAAIPAgAqHwc+ACoP
AgAmHyg6AALyCcIANAAAmppmALhSAOJSUlIAAABSUpoAmgEADzMAAg8CACofbj4AKg4CAFAAAAAAAFBST1AoAAAA/QcAAAAAAAD/BwUAAAAMAAAAQ2FwYWJp
bGl0aWVzIQABAP/////////WUAAAAAAAUFJPUIQDAAACLAAAAAAAAEAFAAAABACEQ29sb3IWAgABACaAPwQAAAIACBAAAAwALwAALAD/gnOGhQU/3dxcvAEA
AgAsgD8UAAS4AQwYAA8sAP///9QA5AMGBAAAAgAIEAAADAAGIAQCEAAAFAAABAAAAgAACAAIBAAPLACnD/wE////5A/0A///2wyoBwoQAADEBw+8B6cCwAAA
xAAABAAAAgAACAAIBAAP3AD/////////CkS3tjY/BAAAJAcANAcEEAAACAAAEgAEHBQAEAAEBAAAGAAPLAAJABwABgQAAAIACBAAAAwABlgAAhAAABQAAAQA
AAIAAAgACAQADywA////EnnR0FA/oqEh5BcMFAAEyAMMGAAAbAMMFAAQAxcAsAAAAKqpKT+npqY+JAAAEQC5zczMPuDfXz+opydsAHXLyko/nJsbFAAPQAAt
BKwADgIAAogACAIABCwAPePiYpgADBQADywATQ4CAA+wAAcCHAAAIAAABAAAAgAACAAIBAAGsAAMGAAKEAAANAAPLAD//////////////1ox+fh44AxA397e
PnALAHgLDBQABGAMABwABgQAAAIACBAAAAwADywAI3WhoCA/ubi4kA0ATAAMFAAEhAAMGAAPLAAJQI2MDD8iAAYCACyAPxQABFgAcZWUFD/n5mYMAQIwACyA
PxQABCwAABwABgQAAAIACBAAAAwABiwABHAAQIGAADwYAAQgAAgCABMEDQB4u7o6P8XERAgBED6oDnSBgIA9/v19zADDP+AA4DjmAOY6AIt/FAACdAAIAgAE
rAB4hYSEPvHwcFQAHD8UAAQsAHmvri4/u7q6LAAMFAAELAAOAgAPhAAHABwAAIQAAAQAAA4AABAAAAQAABAAAAQAABIABFgAMcPCQoQBNfz7e9wADBQABCwA
DgIAAFgACgIABCwARKWkpD5IAAIiACyAPxQABCwAAAIAQNHQUD0kAAAMAAQIAAgUAAQsADGPjg6wADXLyspAAwwUAAQsAAJIAABUAAAEAAACAAAIAAgEAAYs
AHH5+Pg+2dhYXAAAGAAAKAAMFAAPWAAhDgIABGAABgIAD1gAGQS8ArHh4GA+2djYPZ+enggBM0Sim0ABAGAAAAQAAAIAIIA+bBE38fBw0AKVgD/t7Ow+6ejo
FAAEgAB5vbw8Pv/+/pACDBQABCwAAEgABgQAAAIACBAAYIA/AAAAAFBST1AoAAAAGQEAAAAAAAD/DgUAAAATAAAARGVmaW5lc0NhcGFiaWxpdGllcwIAAQDk
UAAAAAAAUFJPUPcAAAABBAAAAAAAAMAFAAAABAAAAERyYWcIAFAAAIGBggUADAIAABsAAgIAEn4HAEEAAACABgDhAACAg4KCggAAggAAAIEQAAAZAEF/gX9/
CAAAEgAPAgASJn9/UgAAOgACAgAigIBIACMAggEAAhcADhAAJIGBHAAVgD8AEIABAHB/f4GCg4ODNAADAgABpgAPAgADTUAAAEABAA8rAAMCAgAQoC4AATgA
IABAEgACfAAQYAsADwIAJAJCAAoCAABlAAACAAQWAAAMAAACAAgQAAQMAAQCAAD8ABCAKwA0EBAQFAAHtgEPAgAyHyhGADIPAgCkH/a4AKQDAgBQAAAAAABQ
Uk9QVgAAAA4EAAAAAAAA/wwFAAAAEQAAAEVtaXNzaW9uRGlyZWN0aW9uEgABAP//5RAEAQBvAQEEBQUBAQAIAR0AEAIGABsEJgAAFAAPAgAzAIcABQIAD48A
Cw8CADBQAQEBAQFQUk9QJQAAAA0BAAAAAAAA/wIFAAAABwAAAEVuYWJsZWQCAQEApB8AuAAcGwAxAFABAQEBAVBST1AoAAAAGQEAAAAAAAD/DgUAAAATAAAA
RmxpcGJvb2tCbGVuZEZyYW1lcwIBAQDkUAEBAQEBUFJPUNkAAAACCAAAAAAAAP8PBQAAABEAAABGbGlwYm9va0ZyYW1lcmF0ZRcAAIA/BAA7IshBBAAToAQA
EyAEAAwQAAQoAAQgAAQQAAQoAAwQAAQoAAQgAAQQAAQoAAQIAAwgAA/gAB0i8EEEAA84AB0PMAD/LiKgQNQBD0gB/y4PQAEtD4gBrW5AQQAAEEIIAAQCAA8g
AS0igEAEACIAQQQAD1AALg+ABTwPkAB9BKgFBJgADxAADQQoAAwIAAw4AASoBQQIAAQwAAQABgQQAA8IAI0EsAAECAAPsAANDygAHWCIQQAAiEFQUk9QlgAA
AGw6AAAAAAAA8jIFAAAAFAAAAEZsaXBib29rSW5jb21wYXRpYmxlATcAAABQYXJ0aWNsZSB0ZXh0dXJlIG11c3QgYmUgMTAyNCBieQgAg3RvIHVzZSBmRgAv
cy47AP////////////////////////////////////////////////////////////////////////////82UG9va3MuUFJPUI4AAAALBAAAAAAAAP8JBQAA
AA4AAABGbGlwYm9va0xheW91dBIAAQD//+uhAgAAAAMCAgICAwIAAAkAIAMCFQAAGAASAAkAAgYADwIAAAkZABADIQABBQAPAgAVGAEpAAJMAI8DAwACAAIC
AnoADQCeAAAlAAE2ABABdgAjAgAGAGEDAQEDAwMOAAkCAABWAJAAAAIAAAAAAQJQUk9QcAAAAAkEAAAAAAAA/wcFAAAADAAAAEZsaXBib29rTW9kZRIAAQD/
/+tPAQABAQADBSIBABsAAgYADwIAAAkZAAENAAEFAA8CACICOgAQAZAAQwEBAQMPAA5LAAIZAAErAAACAAcLAAEaABMBGQAOOwACIQBwAQAAAAABAFBST1Ap
AAAACgQAAAAAAAD/CAUAAAANAAAARmxpcGJvb2tTaXplWAMAAQD//+UfAgEA5FACAgICAlBST1ApAAAACgQAAAAAAAD/CAUAAAANAAAARmxpcGJvb2tTaXpl
WQMAAQD//+UfAgEA5FACAgICAlBST1A7AAAAGQEAAAAAAAD1DgUAAAATAAAARmxpcGJvb2tTdGFydFJhbmRvbQIAAQAdAQEABRsADwIAZR8BeQAmD74ADlAA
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
ZG93cwIAAAEAUFJPUCIAAAA2AAAAAAAAAP8IBgAAAA0AAABTb3VyY2VBc3NldElkGwABAAdQAAEBAQFQUk9QFwAAAB0AAAAAAAAA5gYAAAAEAAAAVGFncwEA
AQBQAAAAAABQUk9QKAAAAJwAAAAAAAAA/w4HAAAAEwAAAEF0dHJpYnV0ZXNTZXJpYWxpemUBAAEAZ1AAAAAAAFBST1AhAAAAFQEAAAAAAAD/BwcAAAAMAAAA
Q2FwYWJpbGl0aWVzIQABAOdQAAAAAABQUk9QNgAAAD0AAAAAAAAA9hMHAAAAFAAAAENlbGVzdGlhbEJvZGllc1Nob3duAgEBAQEAAgARAAQAsAAAAAEAAQEB
AAEAUFJPUCgAAAA8AAAAAAAAAP8OBwAAABMAAABEZWZpbmVzQ2FwYWJpbGl0aWVzAgABAAdQAAAAAABQUk9QSwAAAJgAAAAAAAAA/w4HAAAADwAAAE1vb25B
bmd1bGFyU2l6ZQQAgoIAggEAACJ+ghkAXwBgYABgAQAAIiNgGQAfAAEABB/XGAAEBAIAgAoAAAAAAAAAUFJPUFoAAABtAwAAAAAAAPcaBwAAAA0AAABNb29u
VGV4dHVyZUlkAQ4AAAByYnhhc3NldGlkOi8vMBcSAP8AOi8vc2t5L21vb24uanBnGwD//7kB6wKvNDc3NDU4MDM3MdkCOVBuLmpwZ1BST1BgAQAAkAEAAAAA
AADwCAcAAAAEAAAATmFtZQEGAAAAU2F0dXJuCgBgTmVidWxhHQDwDUR1c2sFAAAARWFydGgKAAAARGFyayBTa2llcws8AGBpZ2h0IEwGABAIJgBwdGhlcmVh
bDIA8ANTRk9USAkAAABNb3VudGFpbnNaAGFIZWF2ZW4gAEBwYWNlNQCAc2lsbHlib2IMAIFSZWRzaGlmdCEAQHRvcm1lALNQaW5rIENsb3VkcyQAECCXAACO
AFFCbHVlIEoAAA4AoVVuZGVyd29ybGS7ADBhd24/ALBTb2xpZCBCbGFja4IAYEdhbGF4eWEA8A5XaGl0ZRQAAABIb3Jpem9udGFsIE1pbGt5IFdheSsAAXQA
vHkSAAAAVmVydGljIABxSnVuZ2xlDioAwGFzc2ljIFJvYmxveF0AUFNtb2tl/wCBT2NlYW4gU2tzABBOKgEAWwBgU3Vuc2V0IACQQWZ0ZXJub29uUFJPUPQB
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
]==]

local Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local Map = {}
for i = 1, 64 do
    Map[Alphabet:byte(i)] = i - 1
end

function decode64(s)
    s = (s:gsub("%s", ""))
    local pad = (s:sub(-2) == "==" and 2) or (s:sub(-1) == "=" and 1) or 0
    local out = {}
    for i = 1, #s, 4 do
        local a, b, c, d = s:byte(i, i + 3)
        local v = (Map[a] or 0) * 262144 + (Map[b] or 0) * 4096 + (Map[c] or 0) * 64 + (Map[d] or 0)
        out[#out + 1] = string.char(math.floor(v / 65536), math.floor(v / 256) % 256, v % 256)
    end
    local r = table.concat(out)
    return r:sub(1, #r - pad)
end

local Aura = {} 
do 
    function Aura:Init() 
        self.particles = {} 
        self.connection = nil 
        self.color_connection = nil 
        self.last_color = nil 
        self.storage = {}
        self:Load()
    end 

    function Aura:Load()
        local ok, result = pcall(function()
            return game:GetService("SerializationService"):DeserializeInstancesAsync(buffer.fromstring(decode64(Data)))
        end)
        if not ok or type(result) ~= "table" then
            warn('report this ' .. tostring(result));
            return false;
        end;

        hit_effects:load_particles(result);

        for _, root in next, result do
            local effects = (root.Name == "effects" and root) or root:FindFirstChild("effects", true)
            if effects then
                for _, kind in next, effects:GetChildren() do
                    self.storage[kind.Name] = self.storage[kind.Name] or {}
                    for _, preset in next, kind:GetChildren() do
                        self.storage[kind.Name][preset.Name] = preset
                    end
                end
            end
        end
        for _, root in next, result do
            root.Parent = nil
        end
        return self.storage.aura ~= nil
    end

    function Aura:Get(name)
        for _, presets in next, self.storage do
            if presets[name] then
                return presets[name]
            end
        end
    end
 
    function Aura:Clear() 
        for i = 1, #self.particles do 
            self.particles[i]:Destroy() 
            self.particles[i] = nil 
        end 
        self.particles = {} 
    end 
 
    function Aura:Apply()
        self:Clear()
        local character = LocalPlayer.Character
        if not character then return end
        local selected = getgenv().eteritum.aura.selected
        if type(selected) == "string" then
            selected = {selected}
        end
        if type(selected) ~= "table" then return end
        for _, name in next, selected do
            local aura = self:Get(name)
            if not aura then
                warn("report this " .. tostring(name))
                continue
            end
            local cloned = aura:Clone()
            for _, part in next, cloned:GetChildren() do
                local bodypart = character:FindFirstChild(part.Name)
                if bodypart then
                    for _, child in next, part:GetChildren() do
                        child.Name = "\0\0"
                        child.Parent = bodypart
                        self.particles[#self.particles + 1] = child
                        for _, descendant in next, child:GetDescendants() do
                            if descendant:IsA("ParticleEmitter") or descendant:IsA("Beam") or descendant:IsA("Trail") or descendant:IsA("PointLight") then
                                self.particles[#self.particles + 1] = descendant
                            end
                        end
                    end
                end
            end
            cloned:Destroy()
        end
        self:UpdateColor()
    end 
 
    function Aura:UpdateColor()
        local color = getgenv().eteritum.aura.color
        if not color then return end
        self.last_color = color
        for _, particle in next, self.particles do
            if particle and particle.Parent then
                if particle:IsA("ParticleEmitter") or particle:IsA("Beam") or particle:IsA("Trail") then
                    particle.Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, color),
                        ColorSequenceKeypoint.new(1, color)
                    })
                elseif particle:IsA("PointLight") then
                    particle.Color = color
                end
            end
        end
    end 
 
    function Aura:Enable()
        self:Apply()
        self.connection = LocalPlayer.CharacterAdded:Connect(function()
            task.wait()
            self:Apply()
        end)
        self.color_connection = game:GetService("RunService").Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
            local color = getgenv().eteritum.aura.color
            if color ~= self.last_color then
                self:UpdateColor()
            end
        end))
    end 
 
    function Aura:Disable() 
        self:Clear() 
        if self.connection then 
            self.connection:Disconnect() 
            self.connection = nil 
        end 
        if self.color_connection then 
            self.color_connection:Disconnect() 
            self.color_connection = nil 
        end 
    end 
 
    Aura:Init()
end

table.insert(Library.OnUnload, function()
    hit_effects:stop();
end);

local TextureId = {
    ["beam"] = "rbxassetid://12781852245",
    ["lightning"] = "rbxassetid://446111271",
    ["heartrate"] = "rbxassetid://5830549480",
    ["chain"] = "rbxassetid://9632168658",
    ["glitch"] = "rbxassetid://8089467613",
    ["swirl"] = "rbxassetid://5638168605",
    ["neon"] = "rbxassetid://6361963422"
}

local BulletTracers = {}
function BulletTracers:Create(from_pos, to_pos, lerp_override)
    local total_time = 0
    local elapsed = 0
    local direction = to_pos - from_pos
    local total_distance = direction.Magnitude
    local unit = direction.Unit
    local lerp_speed = math.max(lerp_override or getgenv().eteritum.bullet_tracers.position_lerp, 0.01)
    local fade_duration = getgenv().eteritum.bullet_tracers.lifetime

    local origin_hold = Instance.new("Part")
    origin_hold.Anchored = true
    origin_hold.CanCollide = false
    origin_hold.CanTouch = false
    origin_hold.CanQuery = false
    origin_hold.Transparency = 1
    origin_hold.CFrame = CFrame.new(from_pos)
    origin_hold.Parent = workspace

    local hit_hold = Instance.new("Part")
    hit_hold.Anchored = true
    hit_hold.CanCollide = false
    hit_hold.CanTouch = false
    hit_hold.CanQuery = false
    hit_hold.Transparency = 1
    hit_hold.CFrame = CFrame.new(from_pos)
    hit_hold.Parent = workspace

    local origin_attachment = Instance.new("Attachment")
    origin_attachment.Parent = origin_hold

    local hit_attachment = Instance.new("Attachment")
    hit_attachment.Parent = hit_hold

    local config = getgenv().eteritum.bullet_tracers
    local beams = {}

    for i = 1, config.glow do
        local tracer = Instance.new("Beam")
        tracer.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, config.color_start),
            ColorSequenceKeypoint.new(0.5, config.color_end),
            ColorSequenceKeypoint.new(1, config.color_start)
        })
        tracer.LightInfluence = 0
        tracer.LightEmission = 1
        tracer.TextureSpeed = config.animation_speed
        tracer.TextureLength = 3
        tracer.FaceCamera = true
        tracer.Texture = TextureId[config.texture]
        tracer.TextureMode = Enum.TextureMode.Wrap
        tracer.Attachment0 = origin_attachment
        tracer.Attachment1 = hit_attachment
        tracer.Width0 = config.width0
        tracer.Width1 = config.width1
        tracer.Enabled = true
        tracer.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.1),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(1, 0.3)
        })
        tracer.Parent = workspace
        table.insert(beams, tracer)
    end

    local connection
    connection = RunService.PreRender:Connect(LPH_NO_VIRTUALIZE(function(delta)
        total_time = total_time + delta
        elapsed = elapsed + delta

        local lerp_alpha = math.min(elapsed / lerp_speed, 1)
        hit_hold.CFrame = CFrame.new(from_pos + unit * total_distance * lerp_alpha)

        local alpha = TweenService:GetValue(
            math.clamp(total_time / fade_duration, 0, 1),
            Enum.EasingStyle.Quad,
            Enum.EasingDirection.In
        )

        for _, tracer in next, beams do
            tracer.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.1 + alpha * 0.9),
                NumberSequenceKeypoint.new(0.5, alpha),
                NumberSequenceKeypoint.new(1, 0.3 + alpha * 0.7)
            })
        end

        if total_time >= fade_duration then
            connection:Disconnect()
            for _, tracer in next, beams do
                tracer:Destroy()
            end
            origin_hold:Destroy()
            hit_hold:Destroy()
        end
    end))
end
local original_play = TracerEffect.Play
TracerEffect.Play = LPH_NO_VIRTUALIZE(function(...)
    local args = {...}

    if args[2] and args[2].IsLocal and getgenv().eteritum.bullet_tracers.enabled then
        local muzzle = args[4] and args[4].MuzzlePosition

        for _, raycast_result in next, args[2].RaycastResults do
            if raycast_result.Position and muzzle then
                BulletTracers:Create(muzzle, raycast_result.Position, nil)
            end
        end
        return
    end

    if args[2] and args[2].IsLocal and getgenv().eteritum.custom_tracers.enable then
        args[3] = type(args[3]) == "table" and args[3] or {}
        args[3].Color = typeof(getgenv().eteritum.custom_tracers.custom_color) == "Color3" and ColorSequence.new(getgenv().eteritum.custom_tracers.custom_color) or getgenv().eteritum.custom_tracers.custom_color
    end

    return original_play(unpack(args, 1, 4))
end)


local HitsoundsChanger = {}
do
    function HitsoundsChanger:init()
        self.hitsounds = {
            ["windows xp"] = "rbxassetid://108009100115241",
            ["minecraft bow"] = "rbxassetid://3442683707",
            ["neverlose"] = "rbxassetid://97643101798871",
            ["steve"] = "rbxassetid://132883456216684",
            ["among us"] = "rbxassetid://93866204681438",
            ["bonk"] = "rbxassetid://5766898159",
            ["rust"] = "rbxassetid://1255040462",
            ["fatality"] = "rbxassetid://6534947869",
            ["hitmarker"] = "rbxassetid://133749572213659",
            ["csgo"] = "rbxassetid://5764885315",
            ["creamy"] = "rbxassetid://6759025689",
            ["minecraft success bow hit"] = "rbxassetid://131197435969853",
            ["stars"] = "rbxassetid://132463144859699",
        }
        self.custom_hitsounds = {}
        self.hitsound_list = {}
        for _, v in next, { self.hitsounds, self.custom_hitsounds } do
            for hitsound in next, v do
                table.insert(self.hitsound_list, hitsound)
            end
        end
        self.handler = ClientViewModel.PlayHitmarkerSound
        self.config = getgenv().eteritum.hitsounds
    end

    function HitsoundsChanger:Start()
        if self.active then return end
        self.active = true

        local oldsoundhit; oldsoundhit = hookfunction(self.handler, newcclosure(function(controller, crit, pitch)
            local hitsound = self.config.selected
            local volume = self.config.volume
            local _pitch = self.config.pitch
            local soundId = self.hitsounds[hitsound] or self.custom_hitsounds[hitsound] or self.hitsounds["windows xp"]

            if soundId and hitsound and volume and _pitch then
                controller:_CreateHitmarkerSound(
                    soundId,
                    volume,
                    pitch,
                    LocalPlayer.PlayerGui,
                    true,
                    1
                )
            end

            if self.config.remove_default then
                return
            end

            return oldsoundhit(controller, crit, pitch)
        end))
    end

    function HitsoundsChanger:Stop()
        if not self.active then return end
        self.active = false
        pcall(restorefunction, self.handler)
    end

    function HitsoundsChanger:PreviewSound(name)
        local id = self.hitsounds[name] or self.custom_hitsounds[name]
        if not id then return end
        local sound = Instance.new("Sound", CoreGui)
        sound.SoundId = id
        sound.Ended:Connect(function()
            sound:Destroy()
        end)
        sound:Play()
    end

    HitsoundsChanger:init()
end


local CameraSpoof
do
-- 反自瞄：只伪造发给服务端的视角，不改本地相机。
-- 旧实现直接拼 utf8 字节，pitch 用了 >255 的码位，服务端会丢弃这个包；
-- 这里改为调用游戏自带的 EncodeCameraRotation，并把相机复制循环的 Utility
-- upvalue 换成代理，确保它确实读到伪造视角。
CameraSpoof = {}
getgenv().WXHUB_CameraSpoof = CameraSpoof

CameraSpoof.original = Utility.EncodeCameraRotation
CameraSpoof.utility = Utility
CameraSpoof.manual = nil
CameraSpoof.Jitter = false

local GetUpvalues = debug.getupvalues or getupvalues
local SetupValue = debug.setupvalue or setupvalue

local function getAntiAim()
	local Settings = getgenv().eteritum and getgenv().eteritum.anti_aim
	if type(Settings) ~= "table" then
		return nil
	end

	return Settings
end

function CameraSpoof:GetAntiAimAngles(Rotation)
	local Settings = getAntiAim()
	if not Settings or not Settings.enable then
		return nil
	end

	local Base = typeof(Rotation) == "Vector2" and Rotation or Vector2.new(0, 0)
	local Pitch = Base.X
	local Yaw = Base.Y
	local PitchMode = Settings.pitch_mode or "down"

	if PitchMode == "down" then
		Pitch = -math.pi / 2 + math.rad(tonumber(Settings.pitch_offset) or 0)
	elseif PitchMode == "custom" then
		Pitch = math.rad(tonumber(Settings.pitch_angle) or 0)
	elseif PitchMode == "random" then
		Pitch = math.random() * math.tau
	end

	local YawMode = Settings.yaw_mode or "jitter"

	if YawMode == "spin" then
		Yaw = Base.Y + tick() * 6
	elseif YawMode == "random" then
		Yaw = Base.Y + math.random() * math.tau
	elseif YawMode == "jitter" then
		self.Jitter = not self.Jitter
		local Angle = math.rad(tonumber(Settings.yaw_angle) or 0)
		Yaw = Base.Y + (self.Jitter and Angle or -Angle)
	end

	return Vector2.new(Pitch, Yaw)
end

function CameraSpoof:Encode(Rotation)
	if self.manual then
		return self.original(self.utility, self.manual)
	end

	local Fake = self:GetAntiAimAngles(Rotation)
	if Fake then
		return self.original(self.utility, Fake)
	end

	return self.original(self.utility, Rotation or Vector2.zero)
end

function CameraSpoof:SetManual(Angles)
	self.manual = Angles
end

function CameraSpoof:Install()
	if self.installed then
		return true
	end

	-- 找到 FighterController 的 _CameraReplicationLoop，并替换它实际使用的
	-- Utility 表 upvalue，而不是只改全局 Utility 的函数字段。
	local Meta = getmetatable(FighterController)
	local Proto = type(Meta) == "table" and rawget(Meta, "__index") or nil
	local Loop = type(Proto) == "table" and rawget(Proto, "_CameraReplicationLoop") or nil

	if type(Loop) == "function" then
		local UpvaluesOk, Upvalues = pcall(GetUpvalues, Loop)

		if UpvaluesOk and Upvalues then
			for Index, Value in Upvalues do
				if type(Value) == "table" then
					local ValueMeta = getmetatable(Value)
					local ValueProto = type(ValueMeta) == "table" and rawget(ValueMeta, "__index") or nil
					local HasEncoder = type(ValueProto) == "table" and type(rawget(ValueProto, "EncodeCameraRotation")) == "function"

					if not HasEncoder and type(Value.EncodeCameraRotation) == "function" then
						HasEncoder = true
					end

					if HasEncoder then
						local Shim = setmetatable({
							EncodeCameraRotation = function(Controller, Rotation)
								return CameraSpoof:Encode(Rotation)
							end,
						}, {
							__index = function(_, Key)
								return Value[Key]
							end,
							__newindex = function(_, Key, NewValue)
								Value[Key] = NewValue
							end,
						})

						if pcall(SetupValue, Loop, Index, Shim) then
							self.loopShim = { Loop = Loop, Index = Index, Utility = Value }
							self.installed = true

							return true
						end
					end
				end
			end
		end
	end

	-- 兜底：个别执行器拿不到循环 upvalue 时，回到全局函数替换。
	local Wrapper
	Wrapper = function(Controller, Rotation)
		return CameraSpoof:Encode(Rotation)
	end

	Utility.EncodeCameraRotation = Wrapper
	self.globalWrapper = Wrapper
	self.installed = true

	return true
end

CameraSpoof:Install()

table.insert(Library.OnUnload, function()
	if CameraSpoof.loopShim then
		pcall(SetupValue, CameraSpoof.loopShim.Loop, CameraSpoof.loopShim.Index, CameraSpoof.loopShim.Utility)
		CameraSpoof.loopShim = nil
	end

	if CameraSpoof.globalWrapper and Utility.EncodeCameraRotation == CameraSpoof.globalWrapper then
		Utility.EncodeCameraRotation = CameraSpoof.original
		CameraSpoof.globalWrapper = nil
	end

	CameraSpoof.manual = nil
	CameraSpoof.installed = false

	if getgenv().WXHUB_CameraSpoof == CameraSpoof then
		getgenv().WXHUB_CameraSpoof = nil
	end
end)
end
local originalfullauto = {}

local oldfullauto; oldfullauto = hookfunction(MechanicsController.SimulateInputBegan, function(...)
    local args = {...}

    if not args[1] or not args[1].LocalFighter then
        return oldfullauto(...)
    end

    local item = args[1].LocalFighter.EquippedItem
    if not item or not item.Info or not item.Info.InputSpammingEnabled then
        return oldfullauto(...)
    end

    if originalfullauto[item] == nil then
        originalfullauto[item] = item.Info.InputSpammingEnabled.StartShooting
    end

    item.Info.InputSpammingEnabled.StartShooting = getgenv().eteritum.firing.full_auto and 0 or originalfullauto[item]

    return oldfullauto(...)
end)



game:service'RunService'.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()

if not getgenv().eteritum.removal.remove_molotov then
    return
end
for _,v in workspace:GetChildren() do
if v:IsA("BasePart") and v.Name == "MolotovAnchor" then
v:Destroy()
end
end
end))


local items = localfighter.Items
local slotlocked = false
game:service'RunService'.Heartbeat:Connect(function()

if not Config.swap_weapon.enabled then
    return
end
local equippeditem = localfighter.EquippedItem
if not equippeditem then
    return
end
if not equippeditem:Get("ItemIndex") then
    return
end
local slot = equippeditem:Get("ItemIndex")
if slot ~= 1 and slot ~= 2 then
    slotlocked = false
    return
end
if items[1]:Get("AmmoReserve") == 0 and items[2]:Get("AmmoReserve") == 0 then
    if not Config.swap_weapon.swapmeleewhennoammo then
        return
    end
    localfighter:EquipItem(3)
    return
end
if equippeditem:Get("Ammo") == 0 and not slotlocked then
    local currentswap = slot == 1 and 2 or 1
    if items[currentswap]:Get("AmmoReserve") > 0 or items[currentswap]:Get("Ammo") > 0 then
        slotlocked = true
        localfighter:EquipItem(currentswap)
    end
elseif equippeditem:Get("Ammo") > 0 then
    slotlocked = false
end
end)

local isfullyaimingold; isfullyaimingold = hookfunction(Gun.IsFullyAiming, LPH_NO_VIRTUALIZE(function(...)
if not getgenv().eteritum.firing.no_spread then
	return isfullyaimingold(...)
end
return true

end))
do

    if isfunctionhooked(elimination_slots.Create) then
        restorefunction(elimination_slots.Create)
    end

    local oldkill; oldkill = hookfunction(elimination_slots.Create, LPH_NO_VIRTUALIZE(function(self, ...)
        local args = {...}
        local eliminated_player = args[1]
        if self.FighterInterface and self.FighterInterface.ClientFighter and self.FighterInterface.ClientFighter.IsLocalPlayer then
            if eliminated_player and eliminated_player ~= LocalPlayer and not args[2] then
                if getgenv().eteritum.kill_notify.enabled then
                    local config = getgenv().eteritum.kill_notify
                    local message = config.message
                    message = message:gsub("{target}", eliminated_player.Name)
                    local oldthread = getthreadidentity()
                    setthreadidentity(7)
                    Library:Notify(message, config.duration)
                    setthreadidentity(oldthread)
                end

                if getgenv().eteritum.kill_sound.enabled then
                    local config = getgenv().eteritum.kill_sound
                    local soundId = HitsoundsChanger.hitsounds[config.selected] or HitsoundsChanger.custom_hitsounds[config.selected] or HitsoundsChanger.hitsounds["windows xp"]
                    if soundId then
                        local sound = Instance.new("Sound", game:GetService("SoundService"))
                        sound.SoundId = soundId
                        sound.Volume = config.volume
                        sound:Play()
                        task.delay(5, function() sound:Destroy() end)
                    end
                end
            end
        end
        return oldkill(self, ...)
    end))
end


do
    AspectMatrix = CFrame.new(0,0,0,
        getgenv().eteritum.aspect_ratio.x,0,0,
        0,getgenv().eteritum.aspect_ratio.y,0,
        0,0,1)

    RunService:BindToRenderStep("AspectRatio",
        Enum.RenderPriority.Camera.Value + 1,
         LPH_NO_VIRTUALIZE(function()
            if getgenv().eteritum.aspect_ratio.enable then
                Camera.CFrame = Camera.CFrame * AspectMatrix
             end
         end)
    )

    table.insert(Library.OnUnload, function()
        RunService:UnbindFromRenderStep("AspectRatio")
    end)
end
RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
if not getgenv().eteritum.reload.faster_reload then
    return
end

local localfighter = FighterController.LocalFighter
local equippeditem = localfighter.EquippedItem

if not localfighter then
return
end

if not equippeditem then
return
end

local slot = equippeditem:Get("ItemIndex")
if slot ~= 1 and slot ~= 2 then
return
end
local isreloading = equippeditem._reload_cooldown and tick() < equippeditem._reload_cooldown
if isreloading then
local ammo = equippeditem:Get("Ammo")
local maxammo = equippeditem.Info.MaxAmmo
if ammo == maxammo then
local swapto = slot == 1 and 2 or 1
print("s")
localfighter:EquipItem(swapto)
localfighter:EquipItem(slot)
end
end
end))

local DoubleJumpOld = {
    [7] = getconstants(MechanicsController.DoubleJumpRequest)[7],
    [11] = getconstants(MechanicsController.DoubleJumpRequest)[11]
}

local NoclipBackup = {}
RunService.PreRender:Connect(LPH_NO_VIRTUALIZE(function()
    local noclip_enabled = getgenv().eteritum.character.noclip
    local has_backups = next(NoclipBackup) ~= nil

    if not noclip_enabled and not has_backups then
        return
    end

    local Character = LocalPlayer.Character
    if not Character then return end

    if noclip_enabled then
        for _, Part in Character:GetDescendants() do
            if Part:IsA("BasePart") then
                NoclipBackup[Part] = NoclipBackup[Part] ~= nil and NoclipBackup[Part] or Part.CanCollide
                Part.CanCollide = false
            end
        end
    else
        for Part in pairs(NoclipBackup) do
            if Part.Parent then
                Part.CanCollide = NoclipBackup[Part]
            end

            NoclipBackup[Part] = nil
        end
    end
end))

local __Recoil = Gun._Recoil; Gun._Recoil = LPH_NO_VIRTUALIZE(function(self, multiplier, ...)
	if not getgenv().eteritum.firing.recoil_enabled then
		return __Recoil(self, adjusted_multiplier, ...)
	end
    if not multiplier then
        multiplier = 1
    end

    local adjusted_multiplier = multiplier * (getgenv().eteritum.firing.recoil_modifier / 100)

    return __Recoil(self, adjusted_multiplier, ...)
end)

local OldObjectAdded; OldObjectAdded = hookfunction(SubspaceTripmine._ObjectAdded, newcclosure(function(...)
    local args = {...}

    local Hitbox = args[2]:WaitForChild("Hitbox", 3)
    if not Hitbox then
        return OldObjectAdded(...)
    end

    task.spawn(function()
        while args[2]:IsDescendantOf(workspace) do
            if not getgenv().eteritum.anti_tripmine.enable then
                RunService.Heartbeat:Wait()
                continue
            end

            local mineteamid = args[2]:GetAttribute("TeamID")
            local placedby = args[2]:GetAttribute("PlacedByUserID")
            local fighter = FighterController.LocalFighter

            if not fighter then
                RunService.Heartbeat:Wait()
                continue
            end

            local localteamid = fighter:Get("TeamID")
            local hasour = table.find(getgenv().eteritum.anti_tripmine.trigger, "our")
            local hasenemy = table.find(getgenv().eteritum.anti_tripmine.trigger, "enemy")
            local isour = placedby == LocalPlayer.UserId or mineteamid == localteamid

            if hasour and not hasenemy and not isour then
                RunService.Heartbeat:Wait()
                continue
            end

            if hasenemy and not hasour and isour then
                RunService.Heartbeat:Wait()
                continue
            end

            local localroot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
            if not localroot then
                RunService.Heartbeat:Wait()
                continue
            end

            local closest = nil
            local closestdist = math.huge

            for _, player in Players:GetPlayers() do
                if player == LocalPlayer then continue end
                local character = player.Character
                local root = character and character:FindFirstChild("HumanoidRootPart")
                if not root then continue end

                local playerfighter = nil
                for _, v in FighterController.Objects do
                    if v.Player == player then
                        playerfighter = v
                        break
                    end
                end
                local playerteamid = playerfighter and playerfighter.Get and playerfighter:Get("TeamID")
                if playerteamid == localteamid then continue end

                local dist = (root.Position - Hitbox.Position).Magnitude
                if dist < closestdist then
                    closestdist = dist
                    closest = character
                end
            end

            if not closest then
                RunService.Heartbeat:Wait()
                continue
            end

            local root = closest:FindFirstChild("HumanoidRootPart")
            if not root then
                RunService.Heartbeat:Wait()
                continue
            end

            local trigger = not getgenv().eteritum.anti_tripmine.target_distance or (root.Position - Hitbox.Position).Magnitude <= (getgenv().eteritum.anti_tripmine.distance or 13)
            if not trigger then
                RunService.Heartbeat:Wait()
                continue
            end

            firetouchinterest(Hitbox, localroot, 0)
            firetouchinterest(Hitbox, localroot, 1)

            RunService.Heartbeat:Wait()
        end
    end)

    return OldObjectAdded(...)
end))
local __GetAimSpeed = Gun.GetAimSpeed; Gun.GetAimSpeed = LPH_NO_VIRTUALIZE(function(self)
	if not getgenv().eteritum.firing.aim_enabled then
		return __GetAimSpeed(self)
	end
    local aimspeed = __GetAimSpeed(self)
    return aimspeed * getgenv().eteritum.firing.aim_multiplier
end)

local SpinbotAngle = 0
RunService.PreRender:Connect(function()
    if not getgenv().eteritum.character.spinbot.enabled then
        return
    end
    SpinbotAngle = (SpinbotAngle + getgenv().eteritum.character.spinbot.speed) % 360
    local RootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
    if not RootPart then return end
    RootPart.CFrame = CFrame.new(RootPart.Position) * CFrame.Angles(0, math.rad(SpinbotAngle), 0)
    RootPart.AssemblyAngularVelocity = Vector3.new(0, math.huge, 0)
end)

RunService.PreRender:Connect(LPH_NO_VIRTUALIZE(function(DeltaTime)
    if not getgenv().eteritum.character.fly.enabled then
        return
    end

    local Character = LocalPlayer.Character
    if not Character then
        return
    end

    local HRP = Character:FindFirstChild("HumanoidRootPart")
    local Humanoid = Character:FindFirstChildOfClass("Humanoid")

    if not HRP or not Humanoid then
        return
    end

    local MoveVector = Vector3.zero
    local CameraCFrame = Camera.CFrame

    if ControlsController.CurrentControls == "Touch" then
        local NativeDirection = Humanoid.MoveDirection

        if NativeDirection.Magnitude > 0 then
            local HorizontalRight = Vector3.new(CameraCFrame.RightVector.X, 0, CameraCFrame.RightVector.Z)
            local HorizontalLook = Vector3.new(CameraCFrame.LookVector.X, 0, CameraCFrame.LookVector.Z)

            if HorizontalRight.Magnitude > 0.001 and HorizontalLook.Magnitude > 0.001 then
                local RightInput = NativeDirection:Dot(HorizontalRight.Unit)
                local ForwardInput = NativeDirection:Dot(HorizontalLook.Unit)
                MoveVector += CameraCFrame.RightVector * RightInput
                MoveVector += CameraCFrame.LookVector * ForwardInput
            else
                MoveVector += NativeDirection
            end
        end
    else
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then
            MoveVector += CameraCFrame.LookVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then
            MoveVector -= CameraCFrame.LookVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then
            MoveVector -= CameraCFrame.RightVector
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then
            MoveVector += CameraCFrame.RightVector
        end
    end

    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
        MoveVector += Vector3.new(0, 1, 0)
    end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
        MoveVector -= Vector3.new(0, 1, 0)
    end

    if MoveVector.Magnitude > 0 then
        HRP.CFrame += MoveVector.Unit * getgenv().eteritum.character.fly.speed * DeltaTime
    else
        HRP.CFrame = CFrame.new(HRP.Position) * (HRP.CFrame - HRP.CFrame.Position)
    end

    HRP.AssemblyLinearVelocity = Vector3.zero
    HRP.AssemblyAngularVelocity = Vector3.zero
end))

do -- Animation Player
local animation_player_track = nil
local animation_player_animation = nil
local animation_player_selected = nil
local animation_player_cache = {}
local animation_player_loaded = {}
local animation_player_busy = false
local animation_player_running = true
local last_character_root = nil
local AnimationResolverInsertService = cloneref(game:GetService('InsertService'))

local function animation_player_stop()
    if animation_player_track then
        pcall(animation_player_track.Stop, animation_player_track, 0)
        pcall(animation_player_track.Destroy, animation_player_track)
        animation_player_track = nil
    end
end

local function animation_player_resolve(NumericId)
    NumericId = tonumber(NumericId)
    if not NumericId or NumericId <= 0 then
        return nil
    end
    local Cached = animation_player_cache[NumericId]
    if Cached then
        return Cached
    end

    local Loaded
    animation_player_busy = true
    local Ok = pcall(function()
        Loaded = AnimationResolverInsertService:LoadLocalAsset("rbxassetid://" .. NumericId)
    end)
    animation_player_busy = false

    if not animation_player_running then
        if Loaded then pcall(Loaded.Destroy, Loaded) end
        return nil
    end

    if Ok and Loaded then
        animation_player_loaded[#animation_player_loaded + 1] = Loaded
        local Resolved = Loaded:IsA('Animation') and Loaded or Loaded:FindFirstChildWhichIsA('Animation', true)
        if Resolved then
            animation_player_cache[NumericId] = Resolved
            return Resolved
        end
    end

    local Fallback = Instance.new('Animation')
    Fallback.AnimationId = "rbxassetid://" .. NumericId
    animation_player_cache[NumericId] = Fallback
    return Fallback
end

RunService.PreRender:Connect(LPH_NO_VIRTUALIZE(function(DeltaTime)
    if not animation_player_running or animation_player_busy then
        return
    end

    if not getgenv().eteritum.character.animation_player.enabled then
        animation_player_stop()
        return
    end

    local Character = LocalPlayer.Character
    if not Character then
        return
    end

    local HRP = Character:FindFirstChild("HumanoidRootPart")
    if not HRP then
        return
    end

    if last_character_root ~= HRP then
        last_character_root = HRP
        animation_player_stop()
        animation_player_selected = nil
    end

    local Humanoid = Character:FindFirstChildOfClass("Humanoid")
    if not Humanoid or Humanoid.Health <= 0 then
        animation_player_stop()
        return
    end

    local Selected = getgenv().eteritum.character.animation_player.selected
    if Selected ~= animation_player_selected then
        animation_player_stop()
        animation_player_selected = Selected
    end

    local ResolvedAnimation

    if Selected == 'Custom' then
        local CustomId = getgenv().eteritum.character.animation_player.custom
        local NumericId = tonumber((tostring(CustomId):gsub('%D', '')))
        if not NumericId then
            animation_player_stop()
            return
        end
        ResolvedAnimation = animation_player_resolve(NumericId)
    else
        local PresetId = getgenv().eteritum.character.animation_player.presets[Selected]
        if not PresetId then
            animation_player_stop()
            return
        end
        ResolvedAnimation = animation_player_resolve(PresetId)
    end

    if not ResolvedAnimation then
        animation_player_stop()
        return
    end
    if not animation_player_running or LocalPlayer.Character ~= Character
        or Character:FindFirstChild("HumanoidRootPart") ~= HRP then
        animation_player_stop()
        return
    end

    if animation_player_animation ~= ResolvedAnimation then
        animation_player_stop()
        animation_player_animation = ResolvedAnimation
    end

    local Start = math.clamp(tonumber(getgenv().eteritum.character.animation_player.start_position) or 0, 0, 100)
    local End = math.max(Start, math.clamp(tonumber(getgenv().eteritum.character.animation_player.end_position) or 100, 0, 100))
    local Speed = math.max(0, tonumber(getgenv().eteritum.character.animation_player.speed) or 1)

    if not animation_player_track then
        pcall(function()
            animation_player_track = Humanoid:LoadAnimation(animation_player_animation)
        end)
        if not animation_player_track then
            return
        end
    end

    if not animation_player_track.IsPlaying then
        animation_player_track.Priority = Enum.AnimationPriority.Action4
        animation_player_track.Looped = true
        animation_player_track:Play()
        animation_player_track.TimePosition = animation_player_track.Length * (Start / 100)
    elseif animation_player_track.TimePosition >= animation_player_track.Length * (End / 100) then
        animation_player_track.TimePosition = animation_player_track.Length * (Start / 100)
    end

    animation_player_track:AdjustSpeed(Speed)
end))

table.insert(Library.OnUnload, function()
    animation_player_running = false
    animation_player_stop()
    for _, Loaded in animation_player_loaded do
        pcall(Loaded.Destroy, Loaded)
    end
    for _, Animation in animation_player_cache do
        pcall(Animation.Destroy, Animation)
    end
    table.clear(animation_player_loaded)
    table.clear(animation_player_cache)
end)
end
RunService.PreRender:Connect(function()
    if getgenv().eteritum.character.infinite_jump then
        setconstant(MechanicsController.DoubleJumpRequest, 7, "WalkSpeedMultiplier")
        setconstant(MechanicsController.DoubleJumpRequest, 11, 0)
    else
        setconstant(MechanicsController.DoubleJumpRequest, 7, DoubleJumpOld[7])
        setconstant(MechanicsController.DoubleJumpRequest, 11, DoubleJumpOld[11])
    end
end)

RunService.PreRender:Connect(function()
    if not getgenv().eteritum.character.sliding.slide_boost.enabled then
        return
    end

    if not MechanicsController.IsSliding or not MechanicsController._sliding_velocity then
        return
    end

    MechanicsController._sliding_velocity.Velocity = MechanicsController._sliding_velocity.Velocity * (getgenv().eteritum.character.sliding.slide_boost.speed / 100)
end)

RunService.PreRender:Connect(function()
    if not getgenv().eteritum.character.sliding.auto_slide then
        return
    end

    if MechanicsController.LocalFighter:IsGrounded() and MechanicsController.IsSprinting and not MechanicsController.IsSliding then
        MechanicsController:Slide()
    end
end)

-- 人物移速 / 跳跃高度：直接定位 MechanicsController 的方法和 upvalue。
-- 不再遍历整个 Roblox 函数堆（filtergc 很慢，而且新版已经没有
-- `_GetJumpPower`，所以旧写法既不生效又拖慢启动）。
local WXHUB_MovementHooks = { walk = false, jump = false }
getgenv().WXHUB_MovementHooks = WXHUB_MovementHooks

do
	local Meta = getmetatable(MechanicsController)
	local Proto = type(Meta) == "table" and rawget(Meta, "__index") or nil
	local GetUpvalues = debug.getupvalues or getupvalues
	local SetupValue = debug.setupvalue or setupvalue

	local Restores = {}

	local function GetMethod(Class, Name)
		local Fn = type(Proto) == "table" and rawget(Proto, Name) or nil
		if type(Fn) ~= "function" and type(Class) == "table" then
			Fn = rawget(Class, Name)
		end
		return Fn
	end

	local function GetState(Field)
		local Character = getgenv().eteritum and getgenv().eteritum.character
		local Modifier = Character and Character[Field]
		return Modifier and Modifier.enabled == true, Modifier and Modifier.speed
	end

	local function WrapBase(Value, Constant, Field)
		if type(Value) ~= "table" then
			return nil
		end

		local HasBase, Base = pcall(function()
			return Value[Constant]
		end)

		if not HasBase or Base == nil then
			return nil
		end

		return setmetatable({}, {
			__index = function(_, Key)
				if Key == Constant then
					local Enabled, Speed = GetState(Field)
					if Enabled and Speed then
						return Speed
					end
					return Value[Constant]
				end
				return Value[Key]
			end,
			__newindex = function(_, Key, NewValue)
				Value[Key] = NewValue
			end,
		})
	end

	local function PatchFunction(Fn, Constant, Field, Seen, Depth)
		if type(Fn) ~= "function" or Seen[Fn] or Depth > 2 then
			return false
		end

		Seen[Fn] = true

		local Changed = false
		local Ok, Upvalues = pcall(function()
			return GetUpvalues(Fn)
		end)

		if Ok and Upvalues then
			for Index, Value in Upvalues do
				local Proxy = WrapBase(Value, Constant, Field)

				if Proxy then
					Restores[#Restores + 1] = { Fn = Fn, Index = Index, Value = Value }

					if pcall(SetupValue, Fn, Index, Proxy) then
						Changed = true
					else
						Restores[#Restores] = nil
					end
				end
			end
		end

		if debug.getprotos and debug.getproto then
			local ProtosOk, Protos = pcall(debug.getprotos, Fn)

			if ProtosOk and Protos then
				local function PatchProto(ProtoIndex)
					local SubOk, Sub = pcall(debug.getproto, Fn, ProtoIndex, true)

					if SubOk and type(Sub) == "table" then
						for _, SubFn in pairs(Sub) do
							if type(SubFn) == "function" then
								Changed = PatchFunction(SubFn, Constant, Field, Seen, Depth + 1) or Changed
							end
						end
					end
				end

				if type(Protos) == "table" then
					for _, ProtoIndex in pairs(Protos) do
						PatchProto(ProtoIndex)
					end
				elseif type(Protos) == "function" then
					pcall(function()
						for ProtoIndex in Protos do
							PatchProto(ProtoIndex)
						end
					end)
				end
			end
		end

		return Changed
	end

	local function PatchJumpCallback(Seen)
		local LocalFighter = MechanicsController.LocalFighter or localfighter
		local Signal = LocalFighter and LocalFighter.EntityAdded
		local Head = type(Signal) == "table" and rawget(Signal, "_handlerListHead") or nil
		local Guard = 0

		while type(Head) == "table" and Guard < 64 do
			local Handler = rawget(Head, "_fn")

			if type(Handler) == "function" then
				local HasCustomGravity = false
				local Ok, Constants = pcall(debug.getconstants, Handler)

				if Ok and type(Constants) == "table" then
					for _, Constant in pairs(Constants) do
						if Constant == "CustomGravity" then
							HasCustomGravity = true

							break
						end
					end
				end

				if HasCustomGravity then
					PatchFunction(Handler, "BASE_JUMPPOWER", "jumppower_multiplier", Seen, 0)
				end
			end

			Head = rawget(Head, "_next")
			Guard = Guard + 1
		end
	end

	local WalkSeen = {}
	local JumpSeen = {}

	local WalkFn = GetMethod(MechanicsController, "_GetWalkSpeed")
	if WalkFn then
		WXHUB_MovementHooks.walk = PatchFunction(WalkFn, "BASE_WALKSPEED", "walkspeed_multiplier", WalkSeen, 0)
	end

	-- 再按方法表扫一遍，兼容函数改名/新版本把常量放到别的方法里的情况。
	-- 这是几十个方法的本地 upvalue 检查，不会像 filtergc 那样遍历全局函数堆。
	if type(Proto) == "table" then
		for _, Fn in pairs(Proto) do
			if type(Fn) == "function" then
				WXHUB_MovementHooks.walk = PatchFunction(Fn, "BASE_WALKSPEED", "walkspeed_multiplier", WalkSeen, 0) or WXHUB_MovementHooks.walk
				WXHUB_MovementHooks.jump = PatchFunction(Fn, "BASE_JUMPPOWER", "jumppower_multiplier", JumpSeen, 0) or WXHUB_MovementHooks.jump
			end
		end
	end

	-- 新版本的跳跃常量在 _HookFighter / CustomGravity 回调里。
	PatchJumpCallback(JumpSeen)

	table.insert(Library.OnUnload, function()
		for Index = #Restores, 1, -1 do
			local Entry = Restores[Index]
			pcall(SetupValue, Entry.Fn, Entry.Index, Entry.Value)
		end
	end)

	-- 极少数执行器或未来版本拿不到上面的常量时，退回 Humanoid 属性。
	-- 两个内部 hook 都正常时不会启动这个循环，避免和游戏自身属性互相覆盖。
	if not WXHUB_MovementHooks.walk or not WXHUB_MovementHooks.jump then
		local Saved = setmetatable({}, { __mode = "k" })

		task.spawn(function()
			while task.wait(0.1) do
				if Library.Unloaded then
					break
				end

				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")

				if Humanoid then
					local State = Saved[Humanoid]

					if not State then
						State = {
							WalkSpeed = Humanoid.WalkSpeed,
							JumpPower = Humanoid.JumpPower,
							UseJumpPower = Humanoid.UseJumpPower,
						}
						Saved[Humanoid] = State
					end

					if not WXHUB_MovementHooks.walk then
						local Walk = getgenv().eteritum.character.walkspeed_multiplier

						if Walk.enabled then
							if Humanoid.WalkSpeed ~= Walk.speed then
								Humanoid.WalkSpeed = Walk.speed
							end
						elseif Humanoid.WalkSpeed ~= State.WalkSpeed then
							Humanoid.WalkSpeed = State.WalkSpeed
						end
					end

					if not WXHUB_MovementHooks.jump then
						local Jump = getgenv().eteritum.character.jumppower_multiplier

						if Jump.enabled then
							if Humanoid.UseJumpPower ~= true then
								Humanoid.UseJumpPower = true
							end

							if Humanoid.JumpPower ~= Jump.speed then
								Humanoid.JumpPower = Jump.speed
							end
						else
							if Humanoid.UseJumpPower ~= State.UseJumpPower then
								Humanoid.UseJumpPower = State.UseJumpPower
							end

							if Humanoid.JumpPower ~= State.JumpPower then
								Humanoid.JumpPower = State.JumpPower
							end
						end
					end
				end
			end
		end)
	end
end

local SpoofReplicated = cloneref(game:GetService('ReplicatedStorage'))
local DefaultControls = ControlsController.CurrentControls

do -- FPS / Ping / Server Region Spoof
    local player_gui = LocalPlayer:WaitForChild('PlayerGui')
    local inset_gui = player_gui:WaitForChild('InsetGui')
    local details = inset_gui.MainFrame.Container.RightButtons.Details.Container

    local connection_label = details.Connection.Title
    local region_label = details.ServerRegion.Title

    local real_region = region_label.Text

    local function spoofs()
        return getgenv().eteritum.spoofs
    end

    local function apply_region_spoof()
        if spoofs().server_region.enabled and spoofs().server_region.value ~= '' then
            region_label.Text = spoofs().server_region.value
        else
            region_label.Text = real_region
        end
    end

    region_label:GetPropertyChangedSignal('Text'):Connect(function()
        if spoofs().server_region.enabled and spoofs().server_region.value ~= '' then
            if region_label.Text ~= spoofs().server_region.value then
                region_label.Text = spoofs().server_region.value
            end
        else
            real_region = region_label.Text
        end
    end)

    local old
    old = hookmetamethod(game, '__newindex', LPH_NO_VIRTUALIZE(function(self, property, value)
        if property == 'Text' and type(value) == 'string' then
            if self == connection_label then
                local fps_value = string.match(value, '(%d+)fps')
                local ms_value = string.match(value, '(%d+)ms')

                if fps_value and ms_value then
                    local use_fps = spoofs().fps.enabled and spoofs().fps.value ~= '' and tostring(spoofs().fps.value) or fps_value
                    local use_ping = spoofs().ping.enabled and spoofs().ping.value ~= '' and tostring(spoofs().ping.value) or ms_value

                    value = string.format('%sfps   %sms', use_fps, use_ping)
                end
            elseif self == region_label then
                if spoofs().server_region.enabled and spoofs().server_region.value ~= '' then
                    value = spoofs().server_region.value
                else
                    real_region = value
                end
            end
        end

        return old(self, property, value)
    end))

    getgenv().eteritum_apply_region_spoof = apply_region_spoof
end

do -- Avatar

    
local function ApplyCharacter(user_id)
    local char = LocalPlayer.Character
    if not char then return end
    local humanoid = char:WaitForChild('Humanoid')

    local description = Players:GetHumanoidDescriptionFromUserIdAsync(user_id)
    local model = Players:CreateHumanoidModelFromDescriptionAsync(description, humanoid.RigType)

    local new_pants = model:FindFirstChild('Pants')
    local pants = char:FindFirstChild('Pants')
    if new_pants then
        if not pants then
            pants = Instance.new('Pants', char)
            pants.Name = 'Pants'
        end
        pants.PantsTemplate = new_pants.PantsTemplate
    else
        if pants then
            pants:Destroy()
        end
    end

    local new_shirt = model:FindFirstChild('Shirt')
    local shirt = char:FindFirstChild('Shirt')
    if new_shirt then
        if not shirt then
            shirt = Instance.new('Shirt', char)
            shirt.Name = 'Shirt'
        end
        shirt.ShirtTemplate = new_shirt.ShirtTemplate
    else
        if shirt then
            shirt:Destroy()
        end
    end

    local new_graphic = model:FindFirstChildWhichIsA('ShirtGraphic')
    local graphic = char:FindFirstChildWhichIsA('ShirtGraphic')
    if new_graphic then
        if not graphic then
            graphic = Instance.new('ShirtGraphic', char)
            graphic.Name = 'Shirt Graphic'
        end
        graphic.Graphic = new_graphic.Graphic
    else
        if graphic then
            graphic:Destroy()
        end
    end

    local body_colors = char:FindFirstChild('Body Colors')
    local new_colors = model:FindFirstChildWhichIsA('BodyColors')
    if new_colors then
        if not body_colors then
            body_colors = Instance.new('BodyColors', char)
            body_colors.Name = 'Body Colors'
        end

        local props = {'Head', 'RightLeg', 'LeftLeg', 'RightArm', 'LeftArm', 'Torso'}
        for i, v in next, props do
            body_colors[v .. 'Color3'] = new_colors[v .. 'Color3']
        end
    else
        if body_colors then
            body_colors:Destroy()
        end
    end

    for i, v in next, char:GetChildren() do
        if v:IsA('Accessory') then
            v:Destroy()
        end
    end

    for i, v in next, model:GetChildren() do
        if v:IsA('Accessory') then
            local new = v:Clone()
            for i, v in next, new:GetDescendants() do
                if v:IsA('Weld') then
                    if v.Part0 and char:FindFirstChild(v.Part0.Name) then
                        v.Part0 = char[v.Part0.Name]
                    elseif v.Part1 and char:FindFirstChild(v.Part1.Name) then
                        v.Part1 = char[v.Part1.Name]
                    end
                end
            end
            new.Parent = char
        end
    end

    local new_head = model:FindFirstChild('Head')
    local head = char:FindFirstChild('Head')

    if new_head and head then
        if new_head:IsA('MeshPart') and head:IsA('MeshPart') then
            pcall(head.ApplyMesh, head, new_head)

            if head.MeshId ~= new_head.MeshId then
                head.MeshId = new_head.MeshId
            end

            if head.TextureID ~= new_head.TextureID then
                head.TextureID = new_head.TextureID
            end
        elseif new_head:IsA('Part') and head:IsA('Part') then
            local new_mesh = new_head:FindFirstChildWhichIsA('SpecialMesh')
            local mesh = head:FindFirstChildWhichIsA('SpecialMesh')
            if new_mesh and mesh then
                mesh.MeshId = new_mesh.MeshId
                mesh.TextureId = new_mesh.TextureId
            end
        end

        for i, v in next, head:GetChildren() do
            if v:IsA('Decal') or v:IsA('SurfaceAppearance') or v:IsA('FaceControls') then
                v:Destroy()
            end
        end

        for i, v in next, new_head:GetChildren() do
            if v:IsA('Decal') or v:IsA('SurfaceAppearance') or v:IsA('FaceControls') then
                v:Clone().Parent = head
            end
        end
    end

    model:Destroy()
end

    LocalPlayer.CharacterAdded:Connect(function()
        if not getgenv().eteritum.avatar_spoof.enabled then
            return
        end

        task.wait(0.5)
        ApplyCharacter(getgenv().eteritum.avatar_spoof.user_id)
    end)

    getgenv().eteritum_apply_avatar = ApplyCharacter
end

local apply_def = nil
do -- Backpack Spoofing
local backpack_root_part = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart');
local backpack_lootbox_names = {};
local backpack_lootbox_assets = LocalPlayer.PlayerScripts:FindFirstChild('Assets') and LocalPlayer.PlayerScripts.Assets:FindFirstChild('Lootboxes');

local backpack_variables = {
    ['spawned_ids'] = {};
    ['namecall_original'] = nil;
    ['page_connection'] = nil;
};

local backpack_funcs = {};

if backpack_lootbox_assets then
    for _, box in next, backpack_lootbox_assets:GetChildren() do
        if CosmeticLibrary.Rewards[box.Name] then
            table.insert(backpack_lootbox_names, box.Name);
        end;
    end;
end;

if #backpack_lootbox_names == 0 then
    for name, info in next, CosmeticLibrary.Rewards do
        if info.Type == 'Lootbox' then
            table.insert(backpack_lootbox_names, name);
        end;
    end;

    table.sort(backpack_lootbox_names);
end;

local function notify_data_changed()
    pcall(function()
        local data = PlayerData.CurrentData;

        if not data then
            return;
        end;

        local signal = data:GetDataChangedSignal('UnclaimedRewards');

        if signal and type(signal) == 'table' and signal.Fire then
            signal:Fire(PlayerData:Get('UnclaimedRewards'), 'UnclaimedRewards');
        end;
    end);
end;

local function is_spawned(entry)
    return typeof(entry) == 'table' and rawget(entry, '__spawn_marker') ~= nil;
end;

local function restore_spawns()
    backpack_variables['spawned_ids'] = {};
    local current = PlayerData:Get('UnclaimedRewards');

    if typeof(current) ~= 'table' then
        return;
    end;

    for _, entry in next, current do
        if is_spawned(entry) then
            table.insert(backpack_variables['spawned_ids'], entry);
        end;
    end;
end;

local function roll_lootbox_weighted(name)
    local definition = CosmeticLibrary.Rewards[name];

    if not definition or type(definition.GetContents) ~= 'function' then
        return nil;
    end;

    local ok, contents = pcall(function()
        return definition:GetContents();
    end);

    if not ok or typeof(contents) ~= 'table' or #contents == 0 then
        return nil;
    end;

    local total = 0;

    for _, slot in next, contents do
        total += slot.Weight or 1;
    end;

    if total <= 0 then
        return nil;
    end;

    local roll = math.random() * total;
    local cursor = 0;

    for _, slot in next, contents do
        cursor += slot.Weight or 1;

        if roll <= cursor then
            return slot.Reward;
        end;
    end;

    return nil;
end;

local function play_open_effect(box_name, quantity, position)
    pcall(function()
        local slots = {};

        for _ = 1, quantity do
            local rolled = roll_lootbox_weighted(box_name);

            if rolled then
                table.insert(slots, { RewardData = { Name = rolled.Name; Weapon = rolled.Weapon; Quantity = rolled.Quantity or 1; Type = rolled.Type } });
            end;
        end;

        if #slots == 0 then
            table.insert(slots, { RewardData = { Name = box_name; Weapon = 'IsRandom'; Quantity = 1 } });
        end;

        local effect = require(LocalPlayer.PlayerScripts.Modules.Functions.LootboxEffect);
        local character = LocalPlayer.Character;
        local collect_target = character and character:FindFirstChild('HumanoidRootPart');

        effect(position, box_name, slots, 0, collect_target, nil, nil, Random.new():NextInteger(1, 536870911));
    end);
end;

backpack_funcs.spawn_lootboxes = function()
    if not getgenv().eteritum.backpack_spoof.enabled then
        return false;
    end;

    local settings = getgenv().eteritum.backpack_spoof;
    local name = settings.lootbox;
    local total = math.clamp(settings.count, 1, 999);

    if not CosmeticLibrary.Rewards[name] then
        return false;
    end;

    local ok = pcall(function()
        local current = PlayerData:Get('UnclaimedRewards');

        if typeof(current) ~= 'table' then
            current = {};
        end;

        local existing = nil;

        for _, entry in next, current do
            if is_spawned(entry) and entry.Name == name then
                existing = entry;
                break;
            end;
        end;

        if settings.individual then
            for index = #current, 1, -1 do
                if is_spawned(current[index]) and current[index].Name == name then
                    table.remove(current, index);
                end;
            end;

            for _ = 1, total do
                table.insert(current, { Name = name; Weapon = 'IsRandom'; Quantity = 1; __spawn_marker = {} });
            end;
        else
            if existing then
                local already = existing.Quantity or 0;
                local fresh = math.min(total, 9999 - already);

                if fresh > 0 then
                    existing.Quantity = math.clamp(already + fresh, 1, 9999);
                end;
            else
                table.insert(current, { Name = name; Weapon = 'IsRandom'; Quantity = total; __spawn_marker = {} });
            end;
        end;

        PlayerData:Set('UnclaimedRewards', current);
        restore_spawns();
    end);

    return ok;
end;

backpack_funcs.clear_spawned = function()
    local ok = pcall(function()
        local current = PlayerData:Get('UnclaimedRewards');

        if typeof(current) ~= 'table' then
            return;
        end;

        for index = #current, 1, -1 do
            if is_spawned(current[index]) then
                table.remove(current, index);
            end;
        end;

        PlayerData:Set('UnclaimedRewards', current);
        restore_spawns();
    end);

    return ok;
end;

backpack_funcs.local_use_spawned = function(entry, count)
    count = math.min(count or 1, entry.Quantity or 0);

    if count <= 0 then
        return false;
    end;

    local name = entry.Name;

    local character = LocalPlayer.Character;
    local position = character and character:FindFirstChild('HumanoidRootPart') and character.HumanoidRootPart.Position
        or (backpack_root_part and backpack_root_part.Position)
        or Vector3.new(0, 50, 0);

    local opened = math.min(count, 4);

    for i = 1, opened do
        task.delay((i - 1) * 1.5, function()
            play_open_effect(name, 1, position);
        end);
    end;

    entry.Quantity -= count;

    local current = PlayerData:Get('UnclaimedRewards');

    if typeof(current) == 'table' then
        if entry.Quantity <= 0 then
            for index, other in next, current do
                if other == entry then
                    table.remove(current, index);
                    break;
                end;
            end;
        end;

        PlayerData:Set('UnclaimedRewards', current);
    end;

    restore_spawns();
    notify_data_changed();

    return true;
end;

backpack_variables['namecall_original'] = hookmetamethod(game, '__namecall', LPH_NO_VIRTUALIZE(function(self, ...)
    local method = getnamecallmethod();

    if self and self.Parent == ReplicatedStorage.Remotes.Data and method == 'InvokeServer' and self.Name == 'UseUnclaimedReward' then
        if Library.Unloaded then
            return backpack_variables['namecall_original'](self, ...);
        end;

        local index, count = ...;
        local current = PlayerData:Get('UnclaimedRewards');
        local entry = typeof(current) == 'table' and current[index];

        if is_spawned(entry) and backpack_funcs.local_use_spawned(entry, count) then
            return 'Success';
        end;
    end;

    return backpack_variables['namecall_original'](self, ...);
end));

local backpack_page = require(LocalPlayer.PlayerScripts.Modules.Pages.Backpack);

backpack_variables['page_connection'] = backpack_page.OpenChanged:Connect(function(state)
    if Library.Unloaded then
        backpack_variables['page_connection']:Disconnect();
        return;
    end;

    if state then
        restore_spawns();

        if getgenv().eteritum.backpack_spoof.enabled then
            task.defer(backpack_funcs.spawn_lootboxes);
        end;
    end;
end);

table.insert(Library.OnUnload, function()
    if backpack_variables['page_connection'] then
        backpack_variables['page_connection']:Disconnect();
        backpack_variables['page_connection'] = nil;
    end;

    if backpack_variables['namecall_original'] then
        pcall(function()
            hookmetamethod(game, '__namecall', backpack_variables['namecall_original']);
        end);

        backpack_variables['namecall_original'] = nil;
    end;
end);

getgenv().eteritum_backpack_lootbox_names = backpack_lootbox_names;

apply_def = function(mode)
    if mode == 'clear' then
        local cleared = backpack_funcs.clear_spawned();

        if cleared then
            notify_data_changed();
        end;

        return cleared;
    end;

    if not getgenv().eteritum.backpack_spoof.enabled then
        return false;
    end;

    local ok = backpack_funcs.spawn_lootboxes();

    if ok then
        notify_data_changed();
    end;

    return ok;
end;

getgenv().eteritum_backpack_spoof = apply_def;
end


do -- Device
    local Applied

    task.spawn(function()
        while task.wait(0.25) do
            if Library.Unloaded then
                break
            end

            local Wanted = getgenv().eteritum.device_spoof.enable
                and getgenv().eteritum.device_spoof.deviceselect
                or DefaultControls

            if Wanted ~= Applied then
                Applied = Wanted

                pcall(function()
                    SpoofReplicated.Remotes.Replication.Fighter.SetControls:FireServer(Wanted)
                end)
            end
        end
    end)
end

local RageReplicated = cloneref(game:GetService('ReplicatedStorage'))
local DuelController = require(LocalPlayer.PlayerScripts.Controllers.DuelController)

local UseItem = RageReplicated:FindFirstChild('UseItem', true)
local UpdateState = RageReplicated:FindFirstChild('UpdateState', true)
local UpdateCameraRotation = RageReplicated.Remotes.Replication.Fighter.UpdateCameraRotation

local utf = utf8.char

if getgenv().DesyncController then
	pcall(function() getgenv().DesyncController:Stop() end)
end

if getgenv().RagebotController then
	pcall(function() getgenv().RagebotController:Stop() end)
end

if getgenv().ViewAngleController then
	pcall(function() getgenv().ViewAngleController:Unload() end)
end

local DesyncController = {}
getgenv().DesyncController = DesyncController

do
	function DesyncController:init()
		self.active = false
		self.main = nil
		self.fallback = nil
		self.server_pos = nil
		self.client_pos = nil
		self.client_velocity = nil
		self.ref_client_pos = nil
		self.ref_root_part = nil
		self.velocity_spoof = false
	end

	function DesyncController:Start()
		if self.active then
			return
		end

		self.active = true

		local function NativeDesync()
			LPH_ATTRIBUTES(VM(NONE))
			local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart')

			if not rootPart then
				return
			end

			if self.ref_root_part ~= rootPart then
				self.client_pos = nil
				self.client_velocity = nil
				self.ref_root_part = rootPart
			end
			-- Keep the real snapshot until the render fallback has restored it.
			if not self.client_pos then
				self.ref_client_pos = rootPart.CFrame
			end

			local desyncCFrame = self.server_pos

			if not desyncCFrame then
				return
			end

			self.client_pos = self.client_pos or self.ref_client_pos

			if self.velocity_spoof and UserInputService:IsKeyDown(Enum.KeyCode.E) then
				if not self.client_velocity then
					self.client_velocity = rootPart.AssemblyLinearVelocity
				end

				rootPart.Velocity = Vector3.new(math.random(-1000, 1000), -9e9, math.random(-1000, 1000))
			end

			rootPart.CFrame = desyncCFrame
		end

		self.main = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
			NativeDesync()
		end))

		local function NativeFallback()
			LPH_ATTRIBUTES(VM(NONE))
			local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart')

			if not rootPart then
				return
			end

			local clientCFrame = self.client_pos

			if not clientCFrame or self.ref_root_part ~= rootPart then
				self:SetClient(nil)
				self.client_velocity = nil
				return
			end

			rootPart.CFrame = clientCFrame

			if self.client_velocity then
				rootPart.AssemblyLinearVelocity = self.client_velocity
				self.client_velocity = nil
			end

			self:SetClient(nil)
		end

		self.fallback = RunService:BindToRenderStep('desync_fallback', 101, LPH_NO_VIRTUALIZE(function()
			NativeFallback()
		end))
	end

	function DesyncController:Stop()
		if not self.active then
			return
		end

		self.active = false

		self:SetServer(nil)
		self:SetGlue(nil)

		local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart')
		if rootPart and self.ref_root_part == rootPart then
			if self.client_pos then rootPart.CFrame = self.client_pos end
			if self.client_velocity then rootPart.AssemblyLinearVelocity = self.client_velocity end
		end
		self:SetClient(nil)
		self.client_velocity = nil
		self.ref_client_pos = nil
		self.ref_root_part = nil

		pcall(function()
			RunService:UnbindFromRenderStep('desync_fallback')
			self.main:Disconnect()
		end)

		self.main = nil
		self.fallback = nil
	end

	function DesyncController:SetServer(cf)
		self.server_pos = cf
	end

	function DesyncController:SetClient(cf)
		self.client_pos = cf
	end

	function DesyncController:SetGlue(target)
		local rootPart = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart')

		if not rootPart then
			return
		end

		task.spawn(function()
			setthreadidentity(8)

			pcall(function()
				if InstanceHandle then
					if target then
						sethiddenproperty(rootPart, 'PhysicsRepRootRef', InstanceHandle.new(target))
					else
						sethiddenproperty(rootPart, 'PhysicsRepRootRef', nil)
					end
				else
					sethiddenproperty(rootPart, 'PhysicsRepRootPart', target or workspace.Terrain)
				end
			end)
		end)
	end

	function DesyncController:SetVelocity(state)
		self.velocity_spoof = state
	end

	DesyncController:init()
end

local ViewAngleController = {}
getgenv().ViewAngleController = ViewAngleController

do
	function ViewAngleController:init()
		self.ref = CameraSpoof and CameraSpoof.original or Utility.EncodeCameraRotation
		self.encode_rot = self.ref
		self.angles = nil
	end

	function ViewAngleController:SetViewAngles(pitch, yaw)
		if not pitch then
			self.angles = nil

			if CameraSpoof then
				CameraSpoof:SetManual(nil)
			end

			return
		end

		self.angles = Vector2.new(math.rad(pitch), math.rad(yaw))

		if CameraSpoof then
			CameraSpoof:SetManual(self.angles)
		end

		pcall(function()
			local Encoded = CameraSpoof and CameraSpoof:Encode(self.angles) or self.encode_rot(Utility, self.angles)
			UpdateCameraRotation:FireServer(Encoded, nil)
		end)
	end

	function ViewAngleController:Unload()
		self.angles = nil

		if CameraSpoof then
			CameraSpoof:SetManual(nil)
		end
	end

	ViewAngleController:init()
end

table.insert(Library.OnUnload, function()
	ViewAngleController:Unload()
end)

local RagebotController = {}

getgenv().RagebotController = RagebotController
do 
    local POSITION_SETTLE_DELAY = 0.05
    local CONSTANTS = require(ReplicatedStorage.Modules.CONSTANTS)
    local unitDirections = {}
    for x = -1, 1, 0.1 do
        for y = -1, 1, 0.1 do
            for z = -1, 1, 0.1 do
                if x ~= 0 or y ~= 0 or z ~= 0 then
                    table.insert(unitDirections, Vector3.new(x, y, z).Unit)
                end
            end
        end
    end

    function RagebotController:init() 
        self.active = false 
        self.main = nil 

        self.method = 'Glue Inside'
        self.auto_crouching = false
        self.last_melee = tick()
        self.last_hit = tick()
        self.attack_cache = {}
        self.arrived_target = nil
        self.arrived_at = 0
        self.last_physics_update = 0
        self.last_shot_update = 0

        self.state = 'None'
        self.is_being_attacked = false 
        self.timer = tick()

        self.void_spam_phase = 'hide'
        self.void_spam_phase_end = 0

        self.reload_anims = {
            'EmptyReload', 'EmptyReloadStart', 
            'EmptyReloadSegment', 'EmptyReloadFinish', 
            'Reload'
        }

        local debounce = false 
        localfighter.HealthChanged:Connect(function()
            if debounce then return end 
            debounce = true 
            task.delay((math.random(1,10)/10)+0.5, function() debounce = false end)
            self.timer = tick() + 0.5
        end) 
    end 

    function RagebotController:ComputeMapPositions(matchData)
        local map = matchData.Map
        local model = map and map.Model
        if not model then return end

        local spawns = model:FindFirstChild('Spawns')
        local barriersFolder = model:FindFirstChild('Barriers')
        if not spawns or not barriersFolder then return end

        local origin = Vector3.zero
        local spawnCount = 0
        for _, spawnPart in next, spawns:GetDescendants() do
            if spawnPart:IsA('BasePart') then
                spawnCount += 1
                origin += spawnPart.Position
            end
        end
        if spawnCount > 0 then
            origin /= spawnCount
        elseif DesyncController.client_pos then
            origin = DesyncController.client_pos.Position
        else
            return
        end

        local barriers = barriersFolder:GetChildren()
        if #barriers == 0 then return end

        local candidatePositions = {}
        for _, direction in next, unitDirections do
            local activeBarriers = table.clone(barriers)
            local raycastParameters = RaycastParams.new()
            raycastParameters.FilterDescendantsInstances = activeBarriers
            raycastParameters.FilterType = Enum.RaycastFilterType.Include
            raycastParameters.BruteForceAllSlow = true
            local scaledDirection = direction * 500
            local currentHit = workspace:Raycast(origin, scaledDirection, raycastParameters)
            while true do
                raycastParameters.FilterDescendantsInstances = activeBarriers
                local castOrigin = currentHit and currentHit.Position or origin + scaledDirection
                local nextHit = workspace:Raycast(castOrigin, origin - castOrigin, raycastParameters)
                if nextHit then
                    currentHit = nextHit
                    table.remove(activeBarriers, table.find(activeBarriers, currentHit.Instance))
                else
                    if currentHit then
                        table.insert(candidatePositions, currentHit.Position - direction * 10)
                    end
                    break
                end
            end
        end
        return candidatePositions, origin
    end

    function RagebotController:ResolveCurrentAttack()
        local duel = DuelController:GetDuel(LocalPlayer)
        if not duel then return end

        local attackRecord = self.attack_cache[duel]
        if not attackRecord then
            local mapPositions = self:ComputeMapPositions(duel)
            if not mapPositions or #mapPositions == 0 then return end
            attackRecord = { mapPositions, #mapPositions }
            self.attack_cache[duel] = attackRecord
        end
        return CFrame.new(attackRecord[1][math.random(1, attackRecord[2])])
    end

    function RagebotController:GetVoidCFrame()
        if not CONSTANTS.IS_PRIVATE_SERVER and game.PlaceId == 17625359962 then
            local resolved = self:ResolveCurrentAttack()
            if resolved then return resolved end
        end
        -- A failed map resolver must still hide us instead of exposing the client position.
        return CFrame.new(
            math.random(-10000000, -100000),
            math.random(5000, 10000),
            math.random(-10000000, -100000)
        )
    end

    function RagebotController:GetSettleTime()
        if type(Config.ragebot.void_spam_settle) == 'number' and Config.ragebot.void_spam_settle > 0 then
            return Config.ragebot.void_spam_settle
        end
        local ping = 0
        pcall(function()
            ping = LocalPlayer:GetNetworkPing()
        end)
        if type(ping) ~= 'number' or ping <= 0 then
            pcall(function()
                local stats = game:GetService('Stats')
                local dataPing = stats.Network.ServerStatsItem['Data Ping']:GetValue()
                if type(dataPing) == 'number' and dataPing > 0 then
                    ping = dataPing / 1000
                end
            end)
        end
        if type(ping) ~= 'number' or ping <= 0 then
            ping = 0.08
        end
        return math.clamp(ping * 0.5 + POSITION_SETTLE_DELAY, POSITION_SETTLE_DELAY, 0.35)
    end

    function RagebotController:MarkVoid()
        self.arrived_target = nil
        self.fireCooldown = nil
    end

    function RagebotController:MarkAtTarget(targetPart, currentTime)
        if self.arrived_target ~= targetPart then
            self.arrived_target = targetPart
            self.arrived_at = currentTime
        end
    end


    function RagebotController:ApplyAutoCrouch()
        local shouldCrouch = self.active and Config.ragebot.auto_crouch == true
            and localfighter ~= nil and localfighter:IsActive() == true
        if shouldCrouch or self.auto_crouching then
            UpdateState:FireServer(EnumLibrary:ToEnum('IsCrouching'), shouldCrouch, nil)
        end
        self.auto_crouching = shouldCrouch
    end

    function RagebotController:VoidPhysics(cframe)
        self.last_physics_update = tick() + POSITION_SETTLE_DELAY
        self:MarkVoid()
        DesyncController:SetGlue(nil)
        DesyncController:SetServer(cframe or self:GetVoidCFrame())
        ViewAngleController:SetViewAngles(nil)
    end
function RagebotController:AdvanceVoidSpam()
    if not Config.ragebot.void_spam then return false end
    local now = tick()
    if self.void_spam_phase_end == 0 then
        self.void_spam_phase = 'hide'
        self.void_spam_phase_end = now + math.clamp(Config.ragebot.void_spam_hide, 0.05, 1)
        return true
    end
    if now >= self.void_spam_phase_end then
        if self.void_spam_phase == 'attack' then
            self.void_spam_phase = 'hide'
            self.void_spam_phase_end = now + math.clamp(Config.ragebot.void_spam_hide, 0.05, 1)
            self:MarkVoid()
        else
            self.void_spam_phase = 'attack'
            local settleTime = self:GetSettleTime()
            self.void_spam_phase_end = now + settleTime + math.clamp(Config.ragebot.void_spam_attack, 0.05, 1)
            self.arrived_at = now - settleTime
        end
    end
    return self.void_spam_phase == 'hide'
end

function RagebotController:CanFire(currentTime, deltaTime)
    if not self.arrived_target then return false end
    if currentTime - self.arrived_at < self:GetSettleTime() then return false end
    if currentTime < self.last_physics_update then return false end
    if Config.ragebot.void_spam then
        if self.void_spam_phase ~= 'attack' then return false end
        local buffer = (deltaTime or 0.016)
        if currentTime + buffer >= self.void_spam_phase_end then return false end
    end
    return true
end

    function RagebotController:IsMissingEntityOrInvincible(fighter)
        local entity = fighter.Entity
        if not entity or entity._invincibility_visual then
            return true
        end
        return
    end

    function RagebotController:IsAbove(fighter)
        local item = fighter and fighter.EquippedItem
        if item then
            local success, result = pcall(function()
                if item.Name == 'Riot Shield' then
                    local pitch = math.deg(fighter:GetCameraRotation().X)
                    if 22 < pitch and pitch < 91 then
                        return false
                    end
                    return true
                end
                for i,v in next, fighter.Items do
                    if v.Name == 'Riot Shield' then
                        local pitch = math.deg(fighter:GetCameraRotation().X)
                        if 315 < pitch and pitch < 360 or 0 < pitch and pitch < 91 then
                            return true
                        end
                        return false
                    end
                end
                return nil
            end)

            if success and result ~= nil then
                return result
            end
        end

        return nil
    end

    function RagebotController:GetTarget() 
        local duel = DuelController:GetDuel(LocalPlayer)
        if not duel then return nil end 

        if not localfighter then return nil end 

        if self.target_cache then
            local cachedFighter = self.target_cache.fighter
            local cachedEntity = self.target_cache.entity
            if cachedFighter and cachedFighter:IsActive() and (not cachedFighter.GetHealth or cachedFighter:GetHealth() > 0)
                and cachedEntity and cachedEntity.RootPart and not self:IsMissingEntityOrInvincible(cachedFighter) then
                return self.target_cache
            end
            self.target_cache = nil
        end

        local myTeam = localfighter:Get('TeamID')
        local myEnv = LocalPlayer:GetAttribute('EnvironmentID')
        local origin = self.client_pos and self.client_pos.Position or Camera.CFrame.Position 
        if not origin then return nil end 

        local target, closestDist = nil, math.huge 
        for _, dueler in next, duel.Duelers do 
            if dueler.IsLocalPlayer or dueler._destroyed or dueler._is_ally then continue end 

            local fighter = dueler.ClientFighter 
            if not fighter or not fighter:IsActive() then continue end 
            if fighter.GetHealth and fighter:GetHealth() <= 0 then continue end

            local enemyTeam = fighter:Get('TeamID')
            if myTeam and enemyTeam and enemyTeam == myTeam then continue end

            local enemyPlayer = dueler.Player or fighter.Player
            local enemyEnv = enemyPlayer and enemyPlayer:GetAttribute('EnvironmentID')
            if myEnv and enemyEnv and myEnv ~= enemyEnv then continue end 

            if self:IsMissingEntityOrInvincible(fighter) then continue end

            local entity = fighter.Entity 
            local root = entity and entity.RootPart 
            if not root then continue end 

            local dist = (origin - root.Position).Magnitude 
            if dist > closestDist then continue end 
            
            closestDist = dist 
            target = {
                ['fighter'] = fighter, 
                ['entity'] = entity,
                ['dueler'] = dueler
            }
        end 

        self.target_cache = target
        return target
    end 

    function RagebotController:FireGun(targetRoot, isAbove, targetHitbox, equippedItem) 
        local currentTime = tick()
        if self.fireCooldown and currentTime < self.fireCooldown then return end
        if not self:CanFire(currentTime) then return end
        if currentTime < self.last_physics_update or currentTime < self.last_shot_update then return end
        self.last_shot_update = currentTime + 1 / 120

        local cameraData

        if Config.ragebot.method == 'V1' then
            local headPos = targetHitbox.Position
            local serverCF = DesyncController.server_pos
            if not serverCF then return end
            local serverPos = serverCF.Position
            local cameraCF = CFrame.new(serverPos, headPos)
            local muzzleCF = cameraCF * CFrame.new(0, 0, -0.1)
            local toHead = (headPos - serverPos)
            local dist = toHead.Magnitude
            if dist < 0.001 then dist = 1 end
            local rayDir = toHead / dist
            local localDir = targetHitbox.CFrame:VectorToObjectSpace(rayDir)
            local hs = targetHitbox.Size * 0.5
            local hitLocal = Vector3.new(
                math.clamp(-localDir.X * hs.X * 0.5, -hs.X, hs.X),
                math.clamp(-localDir.Y * hs.Y * 0.5, -hs.Y, hs.Y),
                math.clamp(-localDir.Z * hs.Z * 0.5, -hs.Z, hs.Z)
            )
            cameraData = {
                [utf8.char(0)] = Utility:EncodeCFrame(cameraCF),
                [utf8.char(1)] = Utility:EncodeCFrame(muzzleCF),
                [utf8.char(2)] = targetHitbox,
                [utf8.char(3)] = Utility:EncodeCFrame(CFrame.new(hitLocal)),
            }
        else
            local _, oy, oz = targetRoot.CFrame:ToOrientation()
            local pitch = isAbove and -math.pi / 2 or math.pi / 2
            cameraData = {
                [utf8.char(0)] = {
                    [utf8.char(0)] = -9e37,
                    [utf8.char(1)] = 0,
                    [utf8.char(2)] = 0,
                    [utf8.char(3)] = pitch,
                    [utf8.char(4)] = oy,
                    [utf8.char(5)] = oz
                },
                [utf8.char(1)] = {
                    [utf8.char(0)] = 0,
                    [utf8.char(1)] = isAbove and -90000000 or 90000000,
                    [utf8.char(2)] = 0,
                    [utf8.char(3)] = pitch,
                    [utf8.char(4)] = oy,
                    [utf8.char(5)] = oz
                },
                [utf8.char(2)] = targetHitbox,
                [utf8.char(3)] = {
                    [utf8.char(0)] = 0,
                    [utf8.char(1)] = 1,
                    [utf8.char(2)] = 0,
                    [utf8.char(3)] = 0,
                    [utf8.char(4)] = 0,
                    [utf8.char(5)] = 0
                }
            }
        end

        UseItem.FireServer(UseItem, equippedItem:Get('ObjectID'), EnumLibrary:ToEnum('StartShooting'), {
            [utf8.char(1)] = cameraData,
            [utf8.char(2)] = true
        }, nil)
    end 

    function RagebotController:FireMelee(targetRoot, isAbove, targetHitbox, equippedItem, isHeavy) 
        local currentTime = tick()
        if isHeavy then 
            if not self.melee_delay then 
                self.melee_delay = currentTime + 0.7
            end 
        end 

        local ox, oy, oz = targetRoot.CFrame:ToOrientation()
        local pitch = isAbove and -math.pi / 2 or math.pi / 2

        if isHeavy then 
            ViewAngleController:SetViewAngles(math.deg(ox), math.deg(oy))
        else 
            ViewAngleController:SetViewAngles(math.deg(0), math.deg(-90))
        end 

        if isHeavy and self.melee_delay then 
            if self.melee_delay > currentTime then 
                --Status.Text = 'attacking melee (teleporting)'
                return 
            end 
        end 
        if not self:CanFire(currentTime) then return end

        local origin = {
            [utf8.char(0)] = -9e37,
            [utf8.char(1)] = 0,
            [utf8.char(2)] = 0,
            [utf8.char(3)] = pitch,
            [utf8.char(4)] = math.pi,
            [utf8.char(5)] = math.pi
        }

        local dir = {
            [utf8.char(0)] = 0,
            [utf8.char(1)] = isAbove and -90000000 or 90000000,
            [utf8.char(2)] = 0,
            [utf8.char(3)] = pitch,
            [utf8.char(4)] = math.pi,
            [utf8.char(5)] = math.pi 
        }

        local cameraData = {
            [utf8.char(0)] = origin,
            [utf8.char(1)] = dir,
            [utf8.char(2)] = targetHitbox,
            [utf8.char(3)] = {
                [utf8.char(0)] = 0,
                [utf8.char(1)] = 1,
                [utf8.char(2)] = 0,
                [utf8.char(3)] = 0,
                [utf8.char(4)] = 0,
                [utf8.char(5)] = 0
            }
        }
        
        if self.melee_delay then 
            self.melee_delay = nil 
            self.last_melee = tick() + 0.15
        elseif self.last_melee < tick() then 
            self.last_melee = tick() + 0.15
        end 

        local meleeEnum = isHeavy and EnumLibrary:ToEnum('StartAiming') or EnumLibrary:ToEnum('StartShooting')
        --Status.Text = 'attacking melee (final)'
        for i = 1, 5 do 
                    UseItem.FireServer(UseItem, equippedItem:Get('ObjectID'), meleeEnum, {
            [utf8.char(1)] = cameraData,
            [utf8.char(2)] = isHeavy and EnumLibrary:ToEnum('HeavyAttack1') or nil
        }, nil)
        end 
    end

	function RagebotController:GetAmmo(item)
		if not item or not item.Data then
			return 0, 0
		end

		return item.Data.Ammo or 0, item.Data.AmmoReserve or 0
	end

	function RagebotController:IsEmpty(item)
		local Ammo, Reserve = self:GetAmmo(item)

		if Config.ragebot.swap_when == 'ammo' then
			return Ammo <= 0
		end

		return Ammo <= 0 and Reserve == 0
	end

	function RagebotController:ResolveSlot(fighter)
		--LPH_ATTRIBUTES(VM(NONE))

		local Settings = Config.ragebot
		local Items = fighter.Items

		if Settings.attack_mode == 'melee' then
			return 3, false
		end

		local First = Settings.priority_weapon == 'secondary' and 2 or 1
		local Second = First == 1 and 2 or 1
		if not Items then return nil, true end
		if not Items[First] then
			First, Second = Second, First
		end
		if not Items[First] then return nil, true end

		if not Settings.swap_on_empty then
			return First, false
		end

		local ReloadSlot
		for _, Slot in next, { First, Second } do
			local Item = Items[Slot]
			if Item then
				if not self:IsEmpty(Item) then return Slot, false end
				local _, Reserve = self:GetAmmo(Item)
				if not ReloadSlot and Reserve ~= 0 then ReloadSlot = Slot end
			end
		end

		return ReloadSlot or First, true
	end
function RagebotController:Start()
    if self.active then return end 

    self.active = true
    self:MarkVoid()
    self.void_spam_phase = 'hide'
    self.void_spam_phase_end = 0
        self.fireCooldown = nil
        self.last_physics_update = tick() + POSITION_SETTLE_DELAY
        if Config.ragebot.void_spam then
            DesyncController:SetServer(CFrame.new(2^27, 2^27, 2^27))
        end

        self.main = RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function(deltaTime) 
            self:ApplyAutoCrouch()

            if not localfighter or not localfighter:IsActive() then 
                self:MarkVoid()
                DesyncController:SetServer(nil)
                DesyncController:SetGlue(nil)
                ViewAngleController:SetViewAngles(nil)
                return 
            end 

            local equippedItem = localfighter.EquippedItem 
            if not equippedItem then 
                self:VoidPhysics()
                self.fireCooldown = nil 
                return 
            end 

            local target = self:GetTarget()
            if not target then 
                self:VoidPhysics()
                self.fireCooldown = nil 
                return 
            end 

            local Slot = equippedItem.Data.ItemIndex
            local Wanted, AllDry = self:ResolveSlot(localfighter)
            if Slot ~= Wanted then
                if localfighter.Items and localfighter.Items[Wanted] then
                    task.spawn(localfighter.EquipItem, localfighter, Wanted)
                end
                self.fireCooldown = nil
                self:VoidPhysics()
                return
            end

            local Ammo, Reserve = self:GetAmmo(equippedItem)
            if AllDry or (equippedItem.Info.Type == 'Gun' and Ammo <= 0) then
                if Reserve ~= 0 and not self:IsReloading(localfighter) then
                    task.spawn(function()
                        local Current = getthreadidentity()
                        setthreadidentity(2)
                        pcall(function()
                            local Results = { equippedItem:StartReloading() }
                            table.remove(Results, 1)
                            local Action = table.remove(Results, 1)
                            if not Action then return end
                            local Arguments = {}
                            for Index, Value in next, Results do
                                Arguments[utf8.char(Index)] = Value
                            end
                            UseItem:FireServer(equippedItem:Get('ObjectID'), EnumLibrary:ToEnum(Action), Arguments, nil)
                        end)
                        setthreadidentity(Current)
                    end)
                end
                self.fireCooldown = nil
                self:VoidPhysics()
                return
            end

            local duel = DuelController:GetDuel(LocalPlayer)
            local status = duel and duel:Get('Status')
            if not duel or status ~= 'RoundStarted' then 
                self:VoidPhysics()
                self.fireCooldown = nil 
                return 
            end 

            local targetHitboxes = target.entity._hitboxes 
            local shouldAvoid = false 

            if self:IsReloading(nil) then 
                shouldAvoid = true 
            end 

            if self:IsMissingEntityOrInvincible(target.fighter) then 
                shouldAvoid = true 
            end 

            if tick() < self.timer then 
                shouldAvoid = true 
            end 
            
            local targetRoot = target.entity.RootPart
            local localRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild('HumanoidRootPart')
            if not targetRoot or not localRoot then 
                self:VoidPhysics()
                return 
            end 

            if shouldAvoid then 
                self.fireCooldown = nil 
                self:VoidPhysics()
                return
            end 

            local isAbove = self:IsAbove(target.fighter) ~= false
            local offset = isAbove and Vector3.new(0, -0.7, 0.05) or Vector3.new(0, -3.85, 0.05)
            local serverPos
            
            local targetHitbox = targetHitboxes and targetHitboxes[2]
            if not targetHitbox then
                self:VoidPhysics()
                return
            end
            
            if equippedItem.Info.Type ~= 'Melee' then 
                if self:AdvanceVoidSpam() then
                    self:VoidPhysics(CFrame.new(2^27, 2^27, 2^27))
                    return
                end

                local currentTime = tick()

                if Config.ragebot.method == 'V1' then
                    serverPos = CFrame.new(targetHitbox.Position + Vector3.new(0, 4, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
                    self:MarkAtTarget(targetHitbox, currentTime)
                    DesyncController:SetServer(serverPos)
                else
                    if isAbove then
                        serverPos = targetHitbox.CFrame + offset
                    else
                        serverPos = CFrame.new(targetHitbox.Position + offset, targetHitbox.Position)
                    end

                    DesyncController:SetGlue(targetHitbox)
                    self:MarkAtTarget(targetHitbox, currentTime)
                    DesyncController:SetServer(serverPos)
                end

                if not self.fireCooldown then 
                    self.fireCooldown = currentTime + 0.2
                end 
                if currentTime < self.fireCooldown then return end

                if not self:CanFire(currentTime, deltaTime) then return end

                ViewAngleController:SetViewAngles(0, math.deg(90))
                self:FireGun(targetRoot, isAbove, targetHitbox, equippedItem, deltaTime)
            elseif equippedItem.Name == 'Knife' then 
                local model = target.entity.Model
                local targetHitbox = model and model:FindFirstChild('PhysicalHitboxHead')
                if not targetHitbox then
                    self:VoidPhysics()
                    return
                end

                if isAbove then
                    serverPos = targetHitbox.CFrame + offset
                else
                    serverPos = CFrame.new(targetHitbox.Position + offset, targetHitbox.Position)
                end

                serverPos = CFrame.new((serverPos * CFrame.new(0, 0, 3)).Position, targetHitbox.Position)
                if self.last_melee > tick() then 
                    self:VoidPhysics(CFrame.new(2^27, 2^27, 2^27))
                    return 
                end 
                DesyncController:SetGlue(targetHitbox)
                self:MarkAtTarget(targetHitbox, tick())
                DesyncController:SetServer(serverPos)
                self:FireMelee(targetRoot, isAbove, targetHitbox, equippedItem, true)
            else 
                if isAbove then
                    serverPos = targetHitbox.CFrame + offset
                else
                    serverPos = CFrame.new(targetHitbox.Position + offset, targetHitbox.Position)
                end
                if tick() - self.last_melee < 0.15 then 
                    self:VoidPhysics(CFrame.new(math.random(-100000, -10000), 5, math.random(10000, 50000)))
                    return 
                end 
                DesyncController:SetGlue(targetHitbox)
                self:MarkAtTarget(targetHitbox, tick())
                DesyncController:SetServer(serverPos)

                self:FireMelee(targetRoot, isAbove, targetHitbox, equippedItem, false)
            end 
        end))
    end  

function RagebotController:Stop()
    if not self.active then return end 
    self.active = false 
    self:ApplyAutoCrouch()
    self:MarkVoid()
    self.void_spam_phase = 'hide'
    self.void_spam_phase_end = 0
    self.arrived_target = nil
    self.arrived_at = 0
    self.last_physics_update = 0
    self.last_shot_update = 0
        self.fireCooldown = nil
        self.melee_delay = nil
        DesyncController:SetServer(nil)
        DesyncController:SetGlue(nil)
        ViewAngleController:SetViewAngles(nil)

        pcall(function()
            self.main:Disconnect() 
        end) 

        self.main = nil 
    end 
    
    function RagebotController:IsReloading(fighter)
        fighter = fighter or FighterController.LocalFighter 

        local item = fighter.EquippedItem 
        if not item then return false end 

        local viewmodel = item.ViewModel 
        if not viewmodel then return false end 

        for _, animName in next, self.reload_anims do 
            if viewmodel:IsAnimationPlaying(animName) then 
                return true 
            end 
        end 

        return false 
    end 

    RagebotController:init()
end 

table.insert(Library.OnUnload, function()
	RagebotController:Stop()
	DesyncController:Stop()
end)


local DeepCopy

DeepCopy = function(t)
	local array = {}

	for i, v in next, t do
		if typeof(v) == 'table' and v ~= t then
			array[i] = DeepCopy(v)
		else
			array[i] = v
		end
	end

	return array
end

local Check = {}
do
    function Check:DeflectKatana(EquippedItem)
        if EquippedItem and EquippedItem.Name == 'Katana' then
            local now = tick()

            local attackCooldown = EquippedItem._attack_cooldown
            local deflectCooldown = EquippedItem._deflect_cooldown
            local deflectHash = EquippedItem._deflect_hash

            if not attackCooldown or not deflectCooldown or not deflectHash then
                return false
            end

            return attackCooldown > now and deflectCooldown > now and deflectHash % 2 == 1
        end

        return false
    end

    function Check:Wall(Part)
        local Ray = Ray.new(Camera.CFrame.Position, Part.Position - Camera.CFrame.Position)
        local HitPart = workspace:FindPartOnRayWithIgnoreList(Ray, { LocalPlayer.Character, Part.Parent })

        return not HitPart
    end

    function Check:Flash()
        local FI = localfighter.FighterInterface

        if not FI then
            return false
        end

        for _, v in next, FI do
            if type(v) == 'table' and rawget(v, '_flash_objects') then
                return #v._flash_objects > 0
            end
        end

        return false
    end

    function Check:Smoke()
        return GameplayUtility:GetSmokeCloudsInSphere(Camera.CFrame.Position)[1] ~= nil
    end

    function Check:RiotShield(Player)
        if not Player then
            return false
        end

        local Fighter = FighterController:GetFighter(Player)

        if not Fighter then
            return false
        end

        local Character = Player.Character
        local HRP = Character and Character:FindFirstChild('HumanoidRootPart')

        if not HRP then
            return false
        end

        local EquippedItem = Fighter.EquippedItem
        local EquippedShield = EquippedItem and EquippedItem.Name == 'Riot Shield'
        local PassiveShield = false

        for _, Item in next, Fighter.Items do
            if Item.Name == 'Riot Shield' then
                PassiveShield = true
                break
            end
        end

        if not EquippedShield and not PassiveShield then
            return false
        end

        local AttackDir = (HRP.Position - Camera.CFrame.Position).Unit
        local LookDir = Fighter:GetRotationCFrame().LookVector
        local Diff = (AttackDir - LookDir).Magnitude

        if EquippedShield then
            return Diff > 1.66
        end

        return Diff < 0.77
    end
end

local Targeting = {}

do
    local Cache = {}
    local CacheClock = -1

    function Targeting:IsValid(Entity)
        return Entity.Character and Entity.Character:FindFirstChild('HumanoidRootPart') and Entity:GetAttribute('TeamID') ~= LocalPlayer:GetAttribute('TeamID')
    end

    function Targeting:GetClosest(Settings)
        local Now = os.clock()

        if Now - CacheClock >= 0.015 then
            CacheClock = Now
            table.clear(Cache)
        end

        local Cached = Cache[Settings]

        if Cached ~= nil then
            return Cached or nil
        end

        local Result = self:Resolve(Settings)

        Cache[Settings] = Result or false

        return Result
    end

function Targeting:GetHitPart(Player, Settings)
    if not Settings.action_target_part then
        return Player.Character:FindFirstChild(Settings.hit_part)
    end

    local Ok, Fighter = pcall(FighterController.GetFighter, FighterController, Player)
    if not Ok or not Fighter then
        return Player.Character:FindFirstChild(Settings.hit_part)
    end

    local IsGrounded = Fighter:IsGrounded()

    if IsGrounded then
        local PartName = next(Settings.target_parts_ground)
        if PartName then
            return Player.Character:FindFirstChild(PartName)
        end
        return Player.Character:FindFirstChild(Settings.hit_part)
    else
        local PartName = next(Settings.target_parts_air)
        if PartName then
            return Player.Character:FindFirstChild(PartName)
        end
        return Player.Character:FindFirstChild(Settings.hit_part)
    end
end

    function Targeting:Resolve(Settings)
        local ClosestPlayer = nil
        local ClosestDistance = math.huge
        local Center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

        for _, Player in Players:GetPlayers() do
            if Player == LocalPlayer then
                continue
            end

            if not self:IsValid(Player) then
                continue
            end

            if not LocalPlayer.Character then
                continue
            end

            local Character = Player.Character

            if Character then
                local Humanoid = Character:FindFirstChildWhichIsA('Humanoid')

                if Humanoid and Humanoid.Health == 0 then
                    continue
                end
            end

            local LocalEnvironmentID = LocalPlayer:GetAttribute('EnvironmentID')
            local TargetEnvironmentID = Player:GetAttribute('EnvironmentID')

            if LocalEnvironmentID and TargetEnvironmentID and LocalEnvironmentID ~= TargetEnvironmentID then
                continue
            end

            local TargetFighter = FighterController:GetFighter(Player)

            if not TargetFighter then
                continue
            end

            if Settings.checks.anti_katana then
                local EquippedItem = TargetFighter.EquippedItem

                if EquippedItem and Check:DeflectKatana(EquippedItem) then
                    continue
                end
            end

            local HitPart = self:GetHitPart(Player, Settings)

            if not HitPart then
                continue
            end

            if Settings.checks.visible_only and not Check:Wall(HitPart) then
                continue
            end

            if Settings.checks.riot_shield and Check:RiotShield(Player) then
                continue
            end

            if Settings.checks.flashed and Check:Flash() then
                continue
            end

            if Settings.checks.smoked and Check:Smoke() then
                continue
            end

            local ScreenPos, OnScreen = Camera:WorldToViewportPoint(HitPart.Position)

            if OnScreen then
                local Distance = (Center - Vector2.new(ScreenPos.X, ScreenPos.Y)).Magnitude

                if Distance < ClosestDistance and Distance <= Settings.fov_radius then
                    ClosestPlayer = Player
                    ClosestDistance = Distance
                end
            end
        end

        return ClosestPlayer
    end
end

local function GetMuzzlePos()
	local ViewModels = workspace:FindFirstChild('ViewModels')
	local FirstPerson = ViewModels and ViewModels:FindFirstChild('FirstPerson')

	if FirstPerson then
		for _, Part in FirstPerson:GetDescendants() do
			if Part.Name == '_muzzle' and Part:IsA('Attachment') then
				local Pos = Camera:WorldToViewportPoint(Part.WorldPosition)

				return Vector2.new(Pos.X, Pos.Y)
			end
		end
	end

	return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
end

local HitParts = {
	'HumanoidRootPart',
	'HitboxHead',
	'Head',
	'UpperTorso',
	'LowerTorso',
	'RightUpperArm',
	'RightLowerArm',
	'RightHand',
	'LeftUpperArm',
	'LeftLowerArm',
	'LeftHand',
	'RightUpperLeg',
	'RightLowerLeg',
	'RightFoot',
	'LeftUpperLeg',
	'LeftLowerLeg',
	'LeftFoot'
}


local function GetClosestPart(Player)
    local MousePos = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local Closest = math.huge
    local ClosestPart = nil

    for _, Part in Player.Character:GetChildren() do
        if Part:IsA('BasePart') then
            local Pos, OnScreen = Camera:WorldToViewportPoint(Part.Position)

            if OnScreen then
                local Dist = (MousePos - Vector2.new(Pos.X, Pos.Y)).Magnitude

                if Dist <= Closest then
                    Closest = Dist
                    ClosestPart = Part
                end
            end
        end
    end

    return ClosestPart
end


getgenv().KnifeBackstabLoopId = 0

local KnifeItem = require(game:GetService("Players").LocalPlayer.PlayerScripts.Modules.Items.Knife)

local OldKnifeStartAiming; OldKnifeStartAiming = hookfunction(KnifeItem.StartAiming, function(...)
    local args = table.pack(...)

    if getgenv().eteritum.knife.always_backstab then
        local Fighter = args[1] and args[1].ClientFighter
        local Target = nil

        if Fighter and Fighter.IsLocalPlayer and type(Fighter.GetCameraData) == "function" then
            local CameraData = Fighter:GetCameraData()
            local Part = CameraData and CameraData[utf8.char(2)]
            if typeof(Part) == "Instance" and Part:IsA("BasePart") then
                local TargetModel = Part:FindFirstAncestorOfClass("Model")
                local Humanoid = TargetModel and TargetModel:FindFirstChildOfClass("Humanoid")
                if Humanoid and Humanoid.Health > 0 then
                    Target = TargetModel
                end
            end
        end

        Target = Target or Knife:Closest()
        local BackstabYaw = Knife:Calculate(Target)

        if BackstabYaw then
            getgenv().KnifeBackstabLoopId += 1
            local CurrentId = getgenv().KnifeBackstabLoopId

            local function SendBackstabRotation()
                local Yaw = Knife:Calculate(Target) or BackstabYaw
                game:service'ReplicatedStorage'.Remotes.Replication.Fighter.UpdateCameraRotation:FireServer(
                    Utility:EncodeCameraRotation(Vector2.new(math.rad(0), Yaw)),
                    nil
                )
            end

            SendBackstabRotation()
            task.wait(0.06)
            SendBackstabRotation()

            task.spawn(function()
                local Deadline = os.clock() + 0.25
                while getgenv().KnifeBackstabLoopId == CurrentId and os.clock() < Deadline do
                    SendBackstabRotation()
                    task.wait()
                end
            end)
        end
    end

    return OldKnifeStartAiming(table.unpack(args, 1, args.n))
end)

        local Sorted = {}

        for _, Item in next, ItemLibrary.Items do
            if not Item or not Item.Class or Item.Name == 'MISSING_WEAPON' then
                continue
            end

            Sorted[Item.Class] = Sorted[Item.Class] or {}
            table.insert(Sorted[Item.Class], Item.Name)
        end

        local all_weapons = {}

        for _, weapons in next, Sorted do
            for _, name in next, weapons do
                table.insert(all_weapons, name)
            end
        end

        table.sort(all_weapons)

local raycastParameters = RaycastParams.new()
raycastParameters.FilterType = Enum.RaycastFilterType.Exclude
raycastParameters.IgnoreWater = true

local function rayIsClear(origin, targetPosition, targetCharacter)
	local filter = { LocalPlayer.Character, Camera }
	local viewModels = workspace:FindFirstChild('ViewModels')

	if viewModels then
		table.insert(filter, viewModels)
	end

	raycastParameters.FilterDescendantsInstances = filter

	local result = workspace:Raycast(origin, targetPosition - origin, raycastParameters)

	return result == nil or targetCharacter and result.Instance:IsDescendantOf(targetCharacter), result
end



local origin = {} do
    function origin:getorigin()
        if not LocalPlayer.Character:FindFirstChild('HumanoidRootPart') then
            return Camera.CFrame.Position
        end

        local crouching = false;

        if localfighter then
            croching = localfighter:IsCrouching() or false
        end

        return LocalPlayer.Character:FindFirstChild('HumanoidRootPart').Position + Vector3.new(0, crouching and 0.25 or 1.75, 0)
    end
end
            

local manipulationOffsets = {}

for x = -1, 1 do
	for y = -1, 1 do
		for z = -1, 1 do
			if x ~= 0 or y ~= 0 or z ~= 0 then
				table.insert(manipulationOffsets, Vector3.new(x, y, z).Unit * 9.5)
			end
		end
	end
end

local function CalculateManipulation(origin, targetPosition, targetCharacter, equippedItem)
	if equippedItem and equippedItem.Info and equippedItem.Info.Type == 'Melee' then
		return false
	end

	if rayIsClear(origin, targetPosition, targetCharacter) then
		return true
	end

	for _, offset in manipulationOffsets do
		local offsetOrigin = origin + offset

		if rayIsClear(offsetOrigin, targetPosition, targetCharacter) then
			return true, { c1 = offsetOrigin, c2 = offsetOrigin }
		end
	end

	local _, obstruction = rayIsClear(origin, origin + Vector3.new(0, -5, 0))

	if obstruction and obstruction.Instance:IsA('BasePart') then
		local verticalAdjustment = math.min(obstruction.Instance.Size.Y * 0.99, 9.5 - obstruction.Distance)
		local raisedPosition = origin + Vector3.new(0, -(obstruction.Distance + verticalAdjustment), 0)

		if rayIsClear(raisedPosition, targetPosition, targetCharacter) then
			return true, { c1 = raisedPosition, c2 = raisedPosition }
		end

		local hitboxBody = targetCharacter:FindFirstChild('HitboxBody') or targetCharacter:FindFirstChild('HumanoidRootPart')

		if hitboxBody then
			local hitboxBottom = hitboxBody.Position - Vector3.new(0, hitboxBody.Size.Y / 2.01, 0)

			if rayIsClear(raisedPosition, hitboxBottom, targetCharacter) then
				return true, {
					c1 = raisedPosition,
					c2 = raisedPosition,
					part = hitboxBody,
					h_offset = Vector3.new(0, -hitboxBody.Size.Y / 2.01, 0)
				}
			end
		end
	end

	return false
end

local ManipulationTarget = nil

do
	local SilentPart = nil

	local __GetCameraData = localfighter.GetCameraData; localfighter.GetCameraData = function(Self, ...)
		if select('#', ...) ~= 0 then
			return __GetCameraData(Self, ...)
		end

		SilentPart = nil

		if not Config.silent_aim.enable then
			return __GetCameraData(Self, ...)
		end

		if math.random(1, 100) > Config.silent_aim.hit_chance then
			return __GetCameraData(Self, ...)
		end

		local Closest = Targeting:GetClosest(Config.silent_aim)

		if not Closest or not Closest.Character then
			ManipulationTarget = nil

			return __GetCameraData(Self, ...)
		end

		local HitPart

		if Config.silent_aim.manipulation then
			HitPart = Closest.Character:FindFirstChild('HitboxHead') or Closest.Character:FindFirstChild('HumanoidRootPart')
		elseif Config.silent_aim.action_target_part then
			HitPart = Targeting:GetHitPart(Closest, Config.silent_aim)
		elseif Config.silent_aim.closest_part then
			HitPart = GetClosestPart(Closest, Config.silent_aim)
		else
			HitPart = Closest.Character:FindFirstChild(Config.silent_aim.hit_part)
		end

		if not HitPart then
			return __GetCameraData(Self, ...)
		end

		local manipulation = nil

		if Config.silent_aim.manipulation then
			local allowed
            allowed, manipulation = CalculateManipulation(origin:getorigin(), HitPart.Position, Closest.Character, Self.EquippedItem)

			if not allowed then
				ManipulationTarget = nil

				return __GetCameraData(Self, ...)
			end

			ManipulationTarget = Closest
		end

		local Result = table.pack(__GetCameraData(Self, ...))


		local targetPart = manipulation and manipulation.part or HitPart
		local targetPosition = targetPart.Position
		local cameraFrame = Utility:DecodeCFrame(Result[1][utf8.char(0)])
		local muzzleFrame = Utility:DecodeCFrame(Result[1][utf8.char(1)])

		Result[1][utf8.char(3)] = Utility:EncodeCFrame(CFrame.new(Random.new():NextUnitVector() * 0.1))

		if manipulation then
			if manipulation.c1 then
				cameraFrame = CFrame.new(manipulation.c1) * CFrame.fromOrientation(cameraFrame:ToOrientation())
			end

			if manipulation.c2 then
				muzzleFrame = CFrame.new(manipulation.c2) * CFrame.fromOrientation(muzzleFrame:ToOrientation())
			end

			if manipulation.offset then
				cameraFrame += manipulation.offset
				muzzleFrame += manipulation.offset
			end

			if manipulation.h_offset then
				Result[1][utf8.char(3)] = Utility:EncodeCFrame(CFrame.new(manipulation.h_offset))
			end
		else
			cameraFrame = CFrame.new(cameraFrame.Position, targetPosition)
			muzzleFrame = CFrame.new(muzzleFrame.Position, targetPosition)
		end

		Result[1][utf8.char(0)] = Utility:EncodeCFrame(cameraFrame)
		Result[1][utf8.char(1)] = Utility:EncodeCFrame(muzzleFrame)
		Result[1][utf8.char(2)] = targetPart
		SilentPart = targetPart

		return table.unpack(Result, 1, Result.n)
	end

	local __Char = utf8.char
	local TracerIndex = nil
	local LocalTracers = Gun._LocalTracers
	local TracersEnvironment = getfenv(LocalTracers)

	setfenv(LocalTracers, setmetatable({
		utf8 = setmetatable({
			char = newcclosure(function(...)
				if select(1, ...) ~= 0 or not Config.silent_aim.enable or not SilentPart then
					return __Char(...)
				end

				if not TracerIndex then
					for Index, Value in next, getstack(3) do
						if type(Value) == 'table' and typeof(rawget(Value, '\0')) == 'CFrame' then
							TracerIndex = Index
							break
						end
					end

					if not TracerIndex then
						return __Char(...)
					end
				end

				local Tracer = getstack(3, TracerIndex)

				if type(Tracer) ~= 'table' or typeof(rawget(Tracer, '\0')) ~= 'CFrame' then
					TracerIndex = nil

					return __Char(...)
				end

				Tracer['\0'] = CFrame.lookAt(Tracer['\0'].Position, SilentPart.Position)
				Tracer['\1'] = Tracer['\0']
				Tracer['\2'] = nil
				Tracer['\3'] = nil

				return __Char(...)
			end)
		}, { __index = utf8 })
	}, { __index = TracersEnvironment }))

	table.insert(Library.OnUnload, function()
		localfighter.GetCameraData = __GetCameraData
		setfenv(LocalTracers, TracersEnvironment)
	end)
end




local oldcooldown = {}

RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function()
local fire_modified = getgenv().eteritum.firing.fire_cooldown

if not fire_modified and next(oldcooldown) == nil then
return
end

for _,v in localfighter.Items do
if v.Info.ShootCooldown then
if not oldcooldown[v.Name] then
oldcooldown[v.Name] = v.Info.ShootCooldown
end
if fire_modified then
v.Info.ShootCooldown = getgenv().eteritum.firing.fire_cooldown_delay / 100
else
v.Info.ShootCooldown = oldcooldown[v.Name]
end
end
end
end))

local Aimbot = {}

do
	local AimbotWaiting = false

	function Aimbot:IsScoped()
		local Item = localfighter.EquippedItem

		return Item and Item:Get('IsAiming') or false
	end

	function Aimbot:ShouldRun()
		if Config.aimbot.on_scope == 'enable' then
			return self:IsScoped()
		elseif Config.aimbot.on_scope == 'disable' then
			return not self:IsScoped()
		end

		return true
	end

	Library:Connect(RunService.Heartbeat, LPH_NO_VIRTUALIZE(function()
		if not Config.aimbot.enable or not Aimbot:ShouldRun() then
			AimbotWaiting = false

			return
		end

		local Closest = Targeting:GetClosest(Config.aimbot)

		if not Closest or not Closest.Character then
			AimbotWaiting = false

			return
		end

		if AimbotWaiting then
			return
		end

		AimbotWaiting = true

		task.spawn(function()
			task.wait(Config.aimbot.reaction_time)

			if AimbotWaiting and Closest and Closest.Character then
				local HitPart

				if Config.aimbot.action_target_part then
					HitPart = Targeting:GetHitPart(Closest, Config.aimbot)
				else
					HitPart = Closest.Character:FindFirstChild(Config.aimbot.hit_part)
				end

				if HitPart then
					CameraController:MimicRotation(Camera.CFrame:Lerp(CFrame.new(Camera.CFrame.Position, HitPart.Position), Config.aimbot.smoothing))
				end
			end

			AimbotWaiting = false
		end)
	end))
end

local WeaponConfig = {}

do
	WeaponConfig.__index = WeaponConfig

	function WeaponConfig.new(props)
		local self = setmetatable({}, WeaponConfig)

		self.configs = {}
		self.entry = props
		self.weapon_list = self:GetWeaponList()

		return self
	end

	function WeaponConfig:GetWeaponList()
		local list = {}

		for item, data in next, ItemLibrary.Items do
			if data.Type == 'Gun' then
				table.insert(list, item)
			end
		end

		local missing = table.find(list, 'MISSING_WEAPON')

		if missing then
			table.remove(list, missing)
		end

		table.sort(list)

		return list
	end

	function WeaponConfig:EnsureConfig(name)
		if not self.configs[name] then
			self.configs[name] = DeepCopy(self.entry)
		end

		return self.configs[name]
	end

	function WeaponConfig:GetValue(name, key)
		return self:EnsureConfig(name)[key]
	end

	function WeaponConfig:SetValue(name, key, value)
		self:EnsureConfig(name)[key] = value
	end

	function WeaponConfig:GetConfig(name)
		return self.configs[name] ~= nil and self.configs[name] or nil
	end

	function WeaponConfig:DropConfig(name)
		self.configs[name] = nil
	end
end

local Triggerbot = {}

do
	local TriggerbotShooting = false
	local LastShootTime = 0
	local LastCharacter = nil

	local TriggerParams = RaycastParams.new()
	TriggerParams.FilterType = Enum.RaycastFilterType.Exclude
	TriggerParams.IgnoreWater = true

	Triggerbot.WeaponConfig = WeaponConfig.new({
		override = false,
		reaction_time = 0.05,
		shoot_delay = 0.1,
		disable_on_scope = false,
		checks = {},
		whitelist_part = {},
		team_check = false
	})

	task.spawn(function()
		while task.wait() do
			if Library.Unloaded then
				break
			end

			if not Config.triggerbot.enable then
				TriggerbotShooting = false

				task.wait(1)

				continue
			end


			if not localfighter or not localfighter:IsActive() then
				TriggerbotShooting = false

				continue
			end

			local CurrentItem = localfighter.EquippedItem

			local DisableOnScope = Config.triggerbot.disable_on_scope
			local DisableOnReload = Config.triggerbot.disable_on_reload
			local ShootDelay = Config.triggerbot.shoot_delay
			local ReactionTime = Config.triggerbot.reaction_time
			local Checks = Config.triggerbot.checks
			local TeamCheck = Config.triggerbot.team_check

			local Override = Triggerbot.WeaponConfig:GetConfig(CurrentItem and CurrentItem.Name)

			if Override and Override.override then
				DisableOnScope = Override.disable_on_scope
				ShootDelay = Override.shoot_delay
				ReactionTime = Override.reaction_time
				Checks = Override.checks
				TeamCheck = Override.team_check
			end

			if DisableOnScope and CurrentItem and CurrentItem:Get('IsAiming') then
				TriggerbotShooting = false

				continue
			end

			if DisableOnReload and CurrentItem and CurrentItem._reload_cooldown and tick() < CurrentItem._reload_cooldown then
				TriggerbotShooting = false

				continue
			end

			local Origin = Camera.CFrame.Position
			local Direction = Camera.CFrame.LookVector * 2500

			local Character = LocalPlayer.Character

			if Character ~= LastCharacter then
				LastCharacter = Character

				TriggerParams.FilterDescendantsInstances = { Character }
			end

			local Result = workspace:Raycast(Origin, Direction, TriggerParams)
			local Hit = Result and Result.Instance

			if not Hit then
				TriggerbotShooting = false

				continue
			end

			local HitParent = Hit.Parent
			local Humanoid = HitParent and HitParent:FindFirstChildWhichIsA('Humanoid')

			if not Humanoid or Humanoid.Health <= 0 then
				TriggerbotShooting = false

				continue
			end

			local TargetPlayer = Players:GetPlayerFromCharacter(HitParent)

			if not TargetPlayer then
				TriggerbotShooting = false

				continue
			end

			if TeamCheck and TargetPlayer:GetAttribute('TeamID') == LocalPlayer:GetAttribute('TeamID') then
				TriggerbotShooting = false

				continue
			end

			local Whitelist = Config.triggerbot.whitelist_part

			if Override and Override.override then
				Whitelist = Override.whitelist_part
			end

			if type(Whitelist) == 'table' and #Whitelist > 0 and not table.find(Whitelist, Hit.Name) then
				TriggerbotShooting = false

				continue
			end

			local CanShoot = true

			local localEnv = LocalPlayer:GetAttribute('EnvironmentID')
			local targetEnv = TargetPlayer:GetAttribute('EnvironmentID')
			if localEnv and targetEnv and localEnv ~= targetEnv then
				CanShoot = false
			end

			if CanShoot and Checks.anti_katana then
				local TargetFighter = FighterController:GetFighter(TargetPlayer)

				if TargetFighter then
					local EquippedItem = TargetFighter.EquippedItem

					if EquippedItem and Check:DeflectKatana(EquippedItem) then
						CanShoot = false
					end
				end
			end

			if CanShoot and Checks.visible_only and not Check:Wall(Hit) then
				CanShoot = false
			end

			if CanShoot and Checks.riot_shield and Check:RiotShield(TargetPlayer) then
				CanShoot = false
			end

			if CanShoot and Checks.flashed and Check:Flash() then
				CanShoot = false
			end

			if not CanShoot then
				TriggerbotShooting = false

				continue
			end

			local CurrentTime = tick()

			if not TriggerbotShooting then
				task.wait(ReactionTime)

				TriggerbotShooting = true
				LastShootTime = CurrentTime
			end

			if CurrentTime - LastShootTime >= ShootDelay then
				setthreadidentity(2)
				localfighter:Input('StartShooting')
				setthreadidentity(7)

				LastShootTime = CurrentTime
			end
		end
	end)
end

local SFovGui = Instance.new('ScreenGui', gethui())
SFovGui.ResetOnSpawn = false
SFovGui.IgnoreGuiInset = true

local SFov = Instance.new('Frame', SFovGui)
SFov.AnchorPoint = Vector2.new(0.5, 0.5)
SFov.BorderSizePixel = 0
SFov.Visible = false
SFov.BackgroundColor3 = Color3.new(1, 1, 1)
SFov.BackgroundTransparency = 1
SFov.ZIndex = 5
Instance.new('UICorner', SFov).CornerRadius = UDim.new(1, 0)

local SFovStroke = Instance.new('UIStroke', SFov)
SFovStroke.Color = Color3.new(1, 1, 1)
SFovStroke.Thickness = 1
SFovStroke.Transparency = 0

local SFovFillGradient = Instance.new('UIGradient', SFov)
local SFovStrokeGradient = Instance.new('UIGradient', SFovStroke)

local SFovOutline = Instance.new('Frame', SFovGui)
SFovOutline.AnchorPoint = Vector2.new(0.5, 0.5)
SFovOutline.BorderSizePixel = 0
SFovOutline.Visible = false
SFovOutline.BackgroundTransparency = 1
SFovOutline.ZIndex = 4
Instance.new('UICorner', SFovOutline).CornerRadius = UDim.new(1, 0)

local SFovOutlineStroke = Instance.new('UIStroke', SFovOutline)
SFovOutlineStroke.Color = Color3.new(1, 1, 1)
SFovOutlineStroke.Thickness = 3
SFovOutlineStroke.Transparency = 0

local SFovOutlineGradient = Instance.new('UIGradient', SFovOutlineStroke)

local AFovGui = Instance.new('ScreenGui', gethui())
AFovGui.ResetOnSpawn = false
AFovGui.IgnoreGuiInset = true

local AFov = Instance.new('Frame', AFovGui)
AFov.AnchorPoint = Vector2.new(0.5, 0.5)
AFov.BorderSizePixel = 0
AFov.Visible = false
AFov.BackgroundColor3 = Color3.new(1, 1, 1)
AFov.BackgroundTransparency = 1
AFov.ZIndex = 5
Instance.new('UICorner', AFov).CornerRadius = UDim.new(1, 0)

local AFovStroke = Instance.new('UIStroke', AFov)
AFovStroke.Color = Color3.new(1, 1, 1)
AFovStroke.Thickness = 1
AFovStroke.Transparency = 0

local AFovFillGradient = Instance.new('UIGradient', AFov)
local AFovStrokeGradient = Instance.new('UIGradient', AFovStroke)

local AFovOutline = Instance.new('Frame', AFovGui)
AFovOutline.AnchorPoint = Vector2.new(0.5, 0.5)
AFovOutline.BorderSizePixel = 0
AFovOutline.Visible = false
AFovOutline.BackgroundTransparency = 1
AFovOutline.ZIndex = 4
Instance.new('UICorner', AFovOutline).CornerRadius = UDim.new(1, 0)

local AFovOutlineStroke = Instance.new('UIStroke', AFovOutline)
AFovOutlineStroke.Color = Color3.new(1, 1, 1)
AFovOutlineStroke.Thickness = 3
AFovOutlineStroke.Transparency = 0

local AFovOutlineGradient = Instance.new('UIGradient', AFovOutlineStroke)

table.insert(Library.OnUnload, function()
	SFovGui:Destroy()
	AFovGui:Destroy()
end)

do
	local FovRotation = 0
	local AFovRotation = 0

	local SFovLastPos = nil
	local AFovLastPos = nil

	local function NativeFov(DeltaTime)
		LPH_ATTRIBUTES(VM(NONE))
		local SilentShown = Config.silent_aim.enable and Config.silent_aim.show_fov
		local AimbotShown = Config.aimbot.enable and Config.aimbot.show_fov

		if not SilentShown and not AimbotShown then
			if SFov.Visible then
				SFov.Visible = false
			end

			if SFovOutline.Visible then
				SFovOutline.Visible = false
			end

			if AFov.Visible then
				AFov.Visible = false
			end

			if AFovOutline.Visible then
				AFovOutline.Visible = false
			end

			return
		end

		FovRotation = (FovRotation + Config.silent_aim.fov_rotation_speed * DeltaTime) % 360
		AFovRotation = (AFovRotation + Config.aimbot.fov_rotation_speed * DeltaTime) % 360

		local SCenter = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)

		if not SilentShown and SFov.Visible then
			SFov.Visible = false
		end

		if not SilentShown and SFovOutline.Visible then
			SFovOutline.Visible = false
		end

		if SilentShown then

		local SFovTargetPos = SCenter
		local fov_follow = Config.silent_aim.fov_follow

		if type(fov_follow) == 'table' then
			local found_target = false

			for _, mode in next, fov_follow do
				if mode == 'target' then
					local target = Targeting:GetClosest(Config.silent_aim)

					if target then
						local target_part = target.Character and target.Character:FindFirstChild(Config.silent_aim.hit_part)

						if target_part then
							if Config.silent_aim.manipulation and Config.silent_aim.enable then
								local HitPart = target.Character:FindFirstChild('HitboxHead') or target.Character:FindFirstChild('Head') or target.Character:FindFirstChild('HumanoidRootPart')

								if HitPart then
									local allowed = CalculateManipulation(origin:getorigin(), HitPart.Position, target.Character, nil)

									if allowed then
										local screen_pos, on_screen = Camera:WorldToViewportPoint(target_part.Position)

										if on_screen then
											SFovTargetPos = Vector2.new(screen_pos.X, screen_pos.Y)
											found_target = true

											break
										end
									end
								end
							else
								local screen_pos, on_screen = Camera:WorldToViewportPoint(target_part.Position)

								if on_screen then
									SFovTargetPos = Vector2.new(screen_pos.X, screen_pos.Y)
									found_target = true

									break
								end
							end
						end
					end
				end
			end

			if not found_target then
				for _, mode in next, fov_follow do
					if mode == 'barrel' then
						SFovTargetPos = GetMuzzlePos()

						break
					end
				end
			end
		end

		if not SFovLastPos then
			SFovLastPos = SFovTargetPos
		end

		local lerp_alpha = math.min(Config.silent_aim.fov_lerp * DeltaTime * 60, 1)
		local SFovCurrentPos = SFovLastPos:Lerp(SFovTargetPos, lerp_alpha)

		SFovLastPos = SFovCurrentPos

		local SFovCurrentRadius = Config.silent_aim.fov_radius

		local SFillGradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.silent_aim.fov_fill_color),
			ColorSequenceKeypoint.new(0.5, Config.silent_aim.fov_fill_color2),
			ColorSequenceKeypoint.new(1, Config.silent_aim.fov_fill_color3)
		})

		local SStrokeGradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.silent_aim.fov_color),
			ColorSequenceKeypoint.new(0.5, Config.silent_aim.fov_color2),
			ColorSequenceKeypoint.new(1, Config.silent_aim.fov_color3)
		})

		local SThickness = math.max(Config.silent_aim.fov_thickness, 1)
		local SDiameter = math.max((SFovCurrentRadius * 2) - (SThickness * 2), 0)

		SFov.Visible = Config.silent_aim.enable and Config.silent_aim.show_fov
		SFov.BackgroundColor3 = Color3.new(1, 1, 1)
		SFov.BackgroundTransparency = Config.silent_aim.show_fill and Config.silent_aim.fov_fill_transparency or 1
		SFov.Size = UDim2.fromOffset(SDiameter, SDiameter)
		SFov.Position = UDim2.fromOffset(SFovCurrentPos.X, SFovCurrentPos.Y)
		SFov.Rotation = FovRotation
		SFovStroke.Color = Color3.new(1, 1, 1)
		SFovStroke.Transparency = Config.silent_aim.fov_outline_transparency
		SFovStroke.Thickness = SThickness
		SFovFillGradient.Enabled = Config.silent_aim.show_fill
		SFovFillGradient.Color = SFillGradient
		SFovFillGradient.Rotation = FovRotation
		SFovStrokeGradient.Enabled = true
		SFovStrokeGradient.Color = SStrokeGradient
		SFovStrokeGradient.Rotation = FovRotation

		local SOutlineRadius = SFovCurrentRadius + 1
		local SOutlineDiameter = math.max((SOutlineRadius * 2) - 6, 0)

		SFovOutline.Visible = Config.silent_aim.show_outline
		SFovOutline.Size = UDim2.fromOffset(SOutlineDiameter, SOutlineDiameter)
		SFovOutline.Position = UDim2.fromOffset(SFovCurrentPos.X, SFovCurrentPos.Y)
		SFovOutline.Rotation = FovRotation
		SFovOutlineStroke.Thickness = 3
		SFovOutlineGradient.Transparency = NumberSequence.new(0.7)
		SFovOutlineGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.silent_aim.fov_outline_color),
			ColorSequenceKeypoint.new(0.5, Config.silent_aim.fov_outline_color2),
			ColorSequenceKeypoint.new(1, Config.silent_aim.fov_outline_color3)
		})
		SFovOutlineGradient.Rotation = FovRotation

		end

		if not AimbotShown then
			if AFov.Visible then
				AFov.Visible = false
			end

			if AFovOutline.Visible then
				AFovOutline.Visible = false
			end

			return
		end

		local AFovTargetPos = SCenter
		local afov_follow = Config.aimbot.fov_follow

		if type(afov_follow) == 'table' then
			for _, mode in next, afov_follow do
				if mode == 'target' then
					local target = Targeting:GetClosest(Config.aimbot)

					if target then
						local target_part

						if Config.aimbot.action_target_part then
							target_part = GetClosestPart(target, Config.aimbot)
						else
							target_part = target.Character and target.Character:FindFirstChild(Config.aimbot.hit_part)
						end

						if target_part then
							local screen_pos, on_screen = Camera:WorldToViewportPoint(target_part.Position)

							if on_screen then
								AFovTargetPos = Vector2.new(screen_pos.X, screen_pos.Y)

								break
							end
						end
					end
				elseif mode == 'barrel' then
					AFovTargetPos = GetMuzzlePos()
				end
			end
		end

		if not AFovLastPos then
			AFovLastPos = AFovTargetPos
		end

		local alerp_alpha = math.min(Config.aimbot.fov_lerp * DeltaTime * 60, 1)
		local AFovCurrentPos = AFovLastPos:Lerp(AFovTargetPos, alerp_alpha)

		AFovLastPos = AFovCurrentPos

		local AFovCurrentRadius = Config.aimbot.fov_radius

		local AFillGradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.aimbot.fov_fill_color),
			ColorSequenceKeypoint.new(0.5, Config.aimbot.fov_fill_color2),
			ColorSequenceKeypoint.new(1, Config.aimbot.fov_fill_color3)
		})

		local AStrokeGradient = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.aimbot.fov_color),
			ColorSequenceKeypoint.new(0.5, Config.aimbot.fov_color2),
			ColorSequenceKeypoint.new(1, Config.aimbot.fov_color3)
		})

		local AThickness = math.max(Config.aimbot.fov_thickness, 1)
		local ADiameter = math.max((AFovCurrentRadius * 2) - (AThickness * 2), 0)

		AFov.Visible = Config.aimbot.enable and Config.aimbot.show_fov
		AFov.BackgroundColor3 = Color3.new(1, 1, 1)
		AFov.BackgroundTransparency = Config.aimbot.show_fill and Config.aimbot.fov_fill_transparency or 1
		AFov.Size = UDim2.fromOffset(ADiameter, ADiameter)
		AFov.Position = UDim2.fromOffset(AFovCurrentPos.X, AFovCurrentPos.Y)
		AFov.Rotation = AFovRotation
		AFovStroke.Color = Color3.new(1, 1, 1)
		AFovStroke.Transparency = Config.aimbot.fov_outline_transparency
		AFovStroke.Thickness = AThickness
		AFovFillGradient.Enabled = Config.aimbot.show_fill
		AFovFillGradient.Color = AFillGradient
		AFovFillGradient.Rotation = AFovRotation
		AFovStrokeGradient.Enabled = true
		AFovStrokeGradient.Color = AStrokeGradient
		AFovStrokeGradient.Rotation = AFovRotation

		local AOutlineRadius = AFovCurrentRadius + 1
		local AOutlineDiameter = math.max((AOutlineRadius * 2) - 6, 0)

		AFovOutline.Visible = Config.aimbot.show_outline
		AFovOutline.Size = UDim2.fromOffset(AOutlineDiameter, AOutlineDiameter)
		AFovOutline.Position = UDim2.fromOffset(AFovCurrentPos.X, AFovCurrentPos.Y)
		AFovOutline.Rotation = AFovRotation
		AFovOutlineStroke.Thickness = 3
		AFovOutlineGradient.Transparency = NumberSequence.new(0.7)
		AFovOutlineGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Config.aimbot.fov_outline_color),
			ColorSequenceKeypoint.new(0.5, Config.aimbot.fov_outline_color2),
			ColorSequenceKeypoint.new(1, Config.aimbot.fov_outline_color3)
		})
		AFovOutlineGradient.Rotation = AFovRotation
	end

    RunService.Heartbeat:Connect(LPH_NO_VIRTUALIZE(function(DeltaTime)
		NativeFov(DeltaTime)
    end))
end

local HitParts = {
	'HumanoidRootPart',
	'HitboxHead',
	'Head',
	'UpperTorso',
	'LowerTorso',
	'RightUpperArm',
	'RightLowerArm',
	'RightHand',
	'LeftUpperArm',
	'LeftLowerArm',
	'LeftHand',
	'RightUpperLeg',
	'RightLowerLeg',
	'RightFoot',
	'LeftUpperLeg',
	'LeftLowerLeg',
	'LeftFoot'
}

local function ToList(Value)
	local Result = {}

	if type(Value) ~= 'table' then
		return Result
	end

	for Key, State in next, Value do
		if type(Key) == 'string' then
			if State then
				table.insert(Result, Key)
			end
		elseif type(State) == 'string' then
			table.insert(Result, State)
		end
	end

	return Result
end

local function Has(Value, Item)
	if type(Value) ~= 'table' then
		return false
	end

	if Value[Item] then
		return true
	end

	for Index, Entry in next, Value do
		if Entry == Item then
			return true
		end
	end

	return false
end

local function ApplyChecks(Target, Value)
	Target.riot_shield = Has(Value, 'riot shield')
	Target.anti_katana = Has(Value, 'katana')
	Target.visible_only = Has(Value, 'wall')
	Target.flashed = Has(Value, 'flashed')
	Target.smoked = Has(Value, 'smoked')
end

local function ChecksToList(Target)
	local Result = {}

	if type(Target) ~= 'table' then
		return Result
	end

	if Target.riot_shield then
		table.insert(Result, 'riot shield')
	end

	if Target.anti_katana then
		table.insert(Result, 'katana')
	end

	if Target.visible_only then
		table.insert(Result, 'wall')
	end

	if Target.flashed then
		table.insert(Result, 'flashed')
	end

	return Result
end


local SortedItemList = {};
for _, Item in next, ItemLibrary.Items do
    local Key = Item.Class;
    if not SortedItemList[Key] then
        SortedItemList[Key] = {};
    end;
    if Item.Name == 'MISSING_WEAPON' then continue end;
    table.insert( SortedItemList[Key], Item.Name );
end;

local PickWeapons = ReplicatedStorage.Remotes.Replication.Fighter.PickWeapons;
task.spawn(LPH_NO_VIRTUALIZE(function()
    while task.wait(0.1) do
        if not getgenv().eteritum.auto_loadout.enable then continue end;
        local CurrentPage = Pages.PageSystem.CurrentPage;
        if not localfighter then continue end;
        if localfighter:Get( 'CanPickWeapons' ) ~= true then continue end;
        if not CurrentPage then continue end;
        if CurrentPage.Name ~= 'PickWeapons' then continue end;
        local Loadout = getgenv().eteritum.auto_loadout.loadout;
        local Payload = {};
        for i = 1, localfighter:GetMaxEquippableWeapons() do
            Payload[i] = Loadout[i];
        end;
        PickWeapons:FireServer( Payload );
    end;
end ));
local Window = Library:Window({ Name = 'eteritum', Subtitle = 'developer' })
Window:SetGlow(1)

local Ragebot = Window:Tab('Ragebot')
local Legitbot = Window:Tab('Legitbot')
local Visuals = Window:Tab('Visuals')
local Misc = Window:Tab('Misc')
local Weapons = Window:Tab('Weapons')
local Cosmetic = Window:Tab('Cosmetic')
local Settings = Window:Tab('Settings')

Cosmetic:CosmeticPanel(ItemLibrary, CosmeticLibrary, CosmeticChanger)

local GeneralSide = Legitbot:Section({ Side = 'Left' })
local ConfigSide = Legitbot:Section({ Side = 'Right', Name = 'Silent Aim: Customization', Static = true })

local SilentGeneral = GeneralSide:Group('Silent Aim')
local AimbotGeneral = GeneralSide:Group('Aimbot')
local TriggerGeneral = GeneralSide:Group('Triggerbot')

local SilentConfig = ConfigSide:Page('Silent Aim')
local AimbotConfig = ConfigSide:Page('Aimbot')
local TriggerConfig = ConfigSide:Page('Triggerbot')


do -- Silent Aim
	local EnableToggle = SilentGeneral:Toggle({
		Name = 'Enable',
		Flag = 'silentaim_enable',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.enable = Value
		end
	})

	EnableToggle:Keybind({
		Name = 'Silent Aim',
		Flag = 'silentaim_keybind',
		Mode = 'Always',
		Callback = function(Value)
			Config.silent_aim.enable = EnableToggle.Value and Value or false
		end
	})

	SilentGeneral:Toggle({
		Name = 'Manipulation',
		Flag = 'silentaim_manipulation',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.manipulation = Value
		end
	})

	SilentGeneral:Toggle({
		Name = 'Closest Part',
		Flag = 'silentaim_closest_part',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.closest_part = Value
		end
	})

	SilentGeneral:Toggle({
		Name = 'Action Target Part',
		Flag = 'silentaim_action_target_part',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.action_target_part = Value
		end
	})

	SilentGeneral:Dropdown({
		Name = 'Target Part Ground',
		Flag = 'silentaim_target_parts_ground',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.silent_aim.target_parts_ground = {[Value] = true}
		end
	})

	SilentGeneral:Dropdown({
		Name = 'Target Part Air',
		Flag = 'silentaim_target_parts_air',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.silent_aim.target_parts_air = {[Value] = true}
		end
	})

	SilentGeneral:Dropdown({
		Name = 'FOV Follow',
		Flag = 'silentaim_fov_follow',
		Items = { 'barrel', 'target' },
		Multi = true,
		Default = {},
		Callback = function(Value)
			Config.silent_aim.fov_follow = ToList(Value)
		end
	})

	SilentGeneral:Dropdown({
		Name = 'Hit Part',
		Flag = 'silentaim_hit_part',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.silent_aim.hit_part = Value
		end
	})

	SilentGeneral:Dropdown({
		Name = 'Checks',
		Flag = 'silentaim_anti',
		Items = { 'riot shield', 'katana', 'wall', 'flashed', 'smoked' },
		Multi = true,
		Callback = function(Value)
			ApplyChecks(Config.silent_aim.checks, Value)
		end
	})

	SilentGeneral:Slider({
		Name = 'Hit Chance',
		Flag = 'silentaim_hit_chance',
		Min = 1,
		Max = 100,
		Default = 100,
		Increment = 1,
		Suffix = '%',
		Callback = function(Value)
			Config.silent_aim.hit_chance = Value
		end
	})

	local ShowFovToggle = SilentConfig:Toggle({
		Name = 'Show FOV',
		Flag = 'silentaim_show_fov',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.show_fov = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'silentaim_fov_color',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.silent_aim.fov_color = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'silentaim_fov_color2',
		Default = Color3.fromRGB(255, 255, 255),
		Callback = function(Value)
			Config.silent_aim.fov_color2 = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'silentaim_fov_color3',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.silent_aim.fov_color3 = Value
		end
	})

	local OutlineToggle = SilentConfig:Toggle({
		Name = 'Outline',
		Flag = 'silentaim_fov_outline',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.show_outline = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'silentaim_outline_color',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.silent_aim.fov_outline_color = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'silentaim_outline_color2',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.silent_aim.fov_outline_color2 = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'silentaim_outline_color3',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.silent_aim.fov_outline_color3 = Value
		end
	})

	local ShowFillToggle = SilentConfig:Toggle({
		Name = 'Show Fill',
		Flag = 'silentaim_show_fill',
		Default = false,
		Callback = function(Value)
			Config.silent_aim.show_fill = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'silentaim_fill_color',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.silent_aim.fov_fill_color = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'silentaim_fill_color2',
		Default = Color3.fromRGB(255, 255, 255),
		Callback = function(Value)
			Config.silent_aim.fov_fill_color2 = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'silentaim_fill_color3',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.silent_aim.fov_fill_color3 = Value
		end
	})

	SilentConfig:Slider({
		Name = 'Radius',
		Flag = 'silentaim_fov_radius',
		Min = 1,
		Max = 600,
		Default = 180,
		Increment = 1,
		Suffix = 'px',
		Callback = function(Value)
			Config.silent_aim.fov_radius = Value
		end
	})

	SilentConfig:Slider({
		Name = 'Lerp',
		Flag = 'silentaim_fov_lerp',
		Min = 0.01,
		Max = 1,
		Default = 1,
		Increment = 0.01,
		Suffix = 'x',
		Callback = function(Value)
			Config.silent_aim.fov_lerp = Value
		end
	})

	SilentConfig:Slider({
		Name = 'FOV Transparency',
		Flag = 'silentaim_fov_transparency',
		Min = 0,
		Max = 1,
		Default = 0.2,
		Increment = 0.01,
		Callback = function(Value)
			Config.silent_aim.fov_outline_transparency = Value
		end
	})

	SilentConfig:Slider({
		Name = 'Fill Transparency',
		Flag = 'silentaim_fill_transparency',
		Min = 0,
		Max = 1,
		Default = 0.6,
		Increment = 0.01,
		Callback = function(Value)
			Config.silent_aim.fov_fill_transparency = Value
		end
	})

	SilentConfig:Slider({
		Name = 'Thickness',
		Flag = 'silentaim_fov_thickness',
		Min = 1,
		Max = 10,
		Default = 1,
		Increment = 1,
		Callback = function(Value)
			Config.silent_aim.fov_thickness = Value
		end
	})

	SilentConfig:Slider({
		Name = 'Rotation Speed',
		Flag = 'silentaim_rotation_speed',
		Min = 0,
		Max = 360,
		Default = 90,
		Increment = 1,
		Callback = function(Value)
			Config.silent_aim.fov_rotation_speed = Value
		end
	})
end

do -- Aimbot
	local EnableToggle = AimbotGeneral:Toggle({
		Name = 'Enable',
		Flag = 'aimbot_enable',
		Default = false,
		Callback = function(Value)
			Config.aimbot.enable = Value
		end
	})

	EnableToggle:Keybind({
		Name = 'Aimbot',
		Flag = 'aimbot_keybind',
		Mode = 'Toggle',
		Callback = function(Value)
			Config.aimbot.enable = EnableToggle.Value and Value or false
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'FOV Follow',
		Flag = 'aimbot_fov_follow',
		Items = { 'barrel', 'target' },
		Multi = true,
		Default = {},
		Callback = function(Value)
			Config.aimbot.fov_follow = ToList(Value)
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'Hit Part',
		Flag = 'aimbot_hit_part',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.aimbot.hit_part = Value
		end
	})

	AimbotGeneral:Toggle({
		Name = 'Action Target Part',
		Flag = 'aimbot_action_target_part',
		Default = false,
		Callback = function(Value)
			Config.aimbot.action_target_part = Value
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'Target Part Ground',
		Flag = 'aimbot_target_parts_ground',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.aimbot.target_parts_ground = {[Value] = true}
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'Target Part Air',
		Flag = 'aimbot_target_parts_air',
		Items = HitParts,
		Multi = false,
		Default = 'Head',
		Callback = function(Value)
			Config.aimbot.target_parts_air = {[Value] = true}
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'Checks',
		Flag = 'aimbot_checks',
		Items = { 'riot shield', 'katana', 'wall', 'flashed', 'smoked' },
		Multi = true,
		Callback = function(Value)
			ApplyChecks(Config.aimbot.checks, Value)
		end
	})

	AimbotGeneral:Dropdown({
		Name = 'On Scope',
		Flag = 'aimbot_on_scope',
		Items = { 'disable', 'enable' },
		Multi = false,
		Callback = function(Value)
			Config.aimbot.on_scope = Value
		end
	})

	AimbotGeneral:Slider({
		Name = 'Smoothing',
		Flag = 'aimbot_smoothing',
		Min = 0.1,
		Max = 1,
		Default = 1,
		Increment = 0.01,
		Callback = function(Value)
			Config.aimbot.smoothing = Value
		end
	})

	AimbotGeneral:Slider({
		Name = 'Reaction Time',
		Flag = 'aimbot_reaction_time',
		Min = 0,
		Max = 2,
		Default = 0,
		Increment = 0.05,
		Suffix = 'ms',
		Callback = function(Value)
			Config.aimbot.reaction_time = Value
		end
	})

	local ShowFovToggle = AimbotConfig:Toggle({
		Name = 'Show FOV',
		Flag = 'aimbot_show_fov',
		Default = false,
		Callback = function(Value)
			Config.aimbot.show_fov = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'aimbot_fov_color',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.aimbot.fov_color = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'aimbot_fov_color2',
		Default = Color3.fromRGB(255, 255, 255),
		Callback = function(Value)
			Config.aimbot.fov_color2 = Value
		end
	})

	ShowFovToggle:Colorpicker({
		Flag = 'aimbot_fov_color3',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.aimbot.fov_color3 = Value
		end
	})

	local OutlineToggle = AimbotConfig:Toggle({
		Name = 'Outline',
		Flag = 'aimbot_fov_outline',
		Default = false,
		Callback = function(Value)
			Config.aimbot.show_outline = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'aimbot_outline_color',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.aimbot.fov_outline_color = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'aimbot_outline_color2',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.aimbot.fov_outline_color2 = Value
		end
	})

	OutlineToggle:Colorpicker({
		Flag = 'aimbot_outline_color3',
		Default = Color3.fromRGB(0, 0, 0),
		Callback = function(Value)
			Config.aimbot.fov_outline_color3 = Value
		end
	})

	local ShowFillToggle = AimbotConfig:Toggle({
		Name = 'Show Fill',
		Flag = 'aimbot_show_fill',
		Default = false,
		Callback = function(Value)
			Config.aimbot.show_fill = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'aimbot_fill_color',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.aimbot.fov_fill_color = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'aimbot_fill_color2',
		Default = Color3.fromRGB(255, 255, 255),
		Callback = function(Value)
			Config.aimbot.fov_fill_color2 = Value
		end
	})

	ShowFillToggle:Colorpicker({
		Flag = 'aimbot_fill_color3',
		Default = Color3.fromRGB(120, 81, 166),
		Callback = function(Value)
			Config.aimbot.fov_fill_color3 = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'Radius',
		Flag = 'aimbot_radius',
		Min = 1,
		Max = 600,
		Default = 180,
		Increment = 1,
		Suffix = 'px',
		Callback = function(Value)
			Config.aimbot.fov_radius = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'Lerp',
		Flag = 'aimbot_fov_lerp',
		Min = 0.01,
		Max = 1,
		Default = 1,
		Increment = 0.01,
		Suffix = 'x',
		Callback = function(Value)
			Config.aimbot.fov_lerp = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'Rotation Speed',
		Flag = 'aimbot_rotation_speed',
		Min = 0,
		Max = 360,
		Default = 90,
		Increment = 1,
		Callback = function(Value)
			Config.aimbot.fov_rotation_speed = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'Thickness',
		Flag = 'aimbot_thickness',
		Min = 1,
		Max = 10,
		Default = 1,
		Increment = 1,
		Callback = function(Value)
			Config.aimbot.fov_thickness = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'FOV Transparency',
		Flag = 'aimbot_fov_transparency',
		Min = 0,
		Max = 1,
		Default = 0.2,
		Increment = 0.01,
		Callback = function(Value)
			Config.aimbot.fov_outline_transparency = Value
		end
	})

	AimbotConfig:Slider({
		Name = 'Fill Transparency',
		Flag = 'aimbot_fill_transparency',
		Min = 0,
		Max = 1,
		Default = 0.6,
		Increment = 0.01,
		Callback = function(Value)
			Config.aimbot.fov_fill_transparency = Value
		end
	})
end

do -- Triggerbot
	local EnableToggle = TriggerGeneral:Toggle({
		Name = 'Enable',
		Flag = 'triggerbot_enable',
		Default = false,
		Callback = function(Value)
			Config.triggerbot.enable = Value
		end
	})

	EnableToggle:Keybind({
		Name = 'Triggerbot',
		Flag = 'triggerbot_keybind',
		Mode = 'Toggle',
		Callback = function(Value)
			Config.triggerbot.enable = EnableToggle.Value and Value or false
		end
	})

	TriggerGeneral:Toggle({
		Name = 'Team Check',
		Flag = 'triggerbot_team_check',
		Default = false,
		Callback = function(Value)
			Config.triggerbot.team_check = Value
		end
	})

	TriggerGeneral:Toggle({
		Name = 'Disable On Scope',
		Flag = 'triggerbot_disable_on_scope',
		Default = false,
		Callback = function(Value)
			Config.triggerbot.disable_on_scope = Value
		end
	})

	TriggerGeneral:Toggle({
		Name = 'Disable On Reload',
		Flag = 'triggerbot_disable_on_reload',
		Default = false,
		Callback = function(Value)
			Config.triggerbot.disable_on_reload = Value
		end
	})

	TriggerGeneral:Dropdown({
		Name = 'Checks',
		Flag = 'triggerbot_checks',
		Items = { 'riot shield', 'katana', 'wall', 'flashed' },
		Multi = true,
		Callback = function(Value)
			ApplyChecks(Config.triggerbot.checks, Value)
		end
	})

	TriggerGeneral:Dropdown({
		Name = 'Whitelist Part',
		Flag = 'triggerbot_whitelist_part',
		Items = { 'HitboxHead', 'HitboxBody' },
		Multi = true,
		Callback = function(Value)
			Config.triggerbot.whitelist_part = ToList(Value)
		end
	})

	TriggerGeneral:Slider({
		Name = 'Reaction Time',
		Flag = 'triggerbot_reaction_time',
		Min = 0,
		Max = 1,
		Default = 0.05,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(Value)
			Config.triggerbot.reaction_time = Value
		end
	})

	TriggerGeneral:Slider({
		Name = 'Shoot Delay',
		Flag = 'triggerbot_shoot_delay',
		Min = 0,
		Max = 1,
		Default = 0.1,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(Value)
			Config.triggerbot.shoot_delay = Value
		end
	})

	local WeaponStore = Triggerbot.WeaponConfig

	local OverrideToggle, SelectedItemDropdown, ScopeCheckToggle, ChecksDropdown, WhitelistDropdown, ReactionTimeSlider, ShootDelaySlider
	local SelectedItem, SelectedItemConfig
	local EquippedItem = nil

	local function ApplyWeapon(Name)
		if not Name then
			return
		end

		local Entry = WeaponStore:EnsureConfig(Name)

		if not Entry then
			return
		end

		EquippedItem = Name
		SelectedItem = Name
		SelectedItemConfig = Entry

		OverrideToggle:Set(Entry.override)
		ScopeCheckToggle:Set(Entry.disable_on_scope)
		ChecksDropdown:Set(ChecksToList(Entry.checks))
		WhitelistDropdown:Set(Entry.whitelist_part)
		ReactionTimeSlider:Set(Entry.reaction_time)
		ShootDelaySlider:Set(Entry.shoot_delay)
	end

	OverrideToggle = TriggerConfig:Toggle({
		Name = 'Override Global Configuration',
		Flag = 'triggerbot_override',
		Default = false,
		Callback = function(Value)
			if SelectedItemConfig then
				SelectedItemConfig.override = Value
			end
		end
	})

	SelectedItemDropdown = TriggerConfig:Dropdown({
		Name = 'Selected Item',
		Flag = 'triggerbot_override_item',
		Items = WeaponStore:GetWeaponList(),
		Multi = false,
		Callback = function(Value)
			ApplyWeapon(Value)
		end
	})

	ScopeCheckToggle = TriggerConfig:Toggle({
		Name = 'Disable On Scope',
		Flag = 'triggerbot_scope_check',
		Default = false,
		Callback = function(Value)
			if SelectedItemConfig then
				SelectedItemConfig.disable_on_scope = Value
			end
		end
	})

	ChecksDropdown = TriggerConfig:Dropdown({
		Name = 'Checks',
		Flag = 'triggerbot_checks_config',
		Items = { 'riot shield', 'katana', 'wall', 'flashed' },
		Multi = true,
		Callback = function(Value)
			if SelectedItemConfig then
				ApplyChecks(SelectedItemConfig.checks, Value)
			end
		end
	})

	WhitelistDropdown = TriggerConfig:Dropdown({
		Name = 'Whitelist Part',
		Flag = 'triggerbot_whitelist_part_config',
		Items = { 'HitboxHead', 'HitboxBody' },
		Multi = true,
		Callback = function(Value)
			if SelectedItemConfig then
				SelectedItemConfig.whitelist_part = ToList(Value)
			end
		end
	})

	ReactionTimeSlider = TriggerConfig:Slider({
		Name = 'Reaction Time',
		Flag = 'triggerbot_reaction_time_config',
		Min = 0,
		Max = 1,
		Default = 0.05,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(Value)
			if SelectedItemConfig then
				SelectedItemConfig.reaction_time = Value
			end
		end
	})

	ShootDelaySlider = TriggerConfig:Slider({
		Name = 'Shoot Delay',
		Flag = 'triggerbot_shoot_delay_config',
		Min = 0,
		Max = 1,
		Default = 0.1,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(Value)
			if SelectedItemConfig then
				SelectedItemConfig.shoot_delay = Value
			end
		end
	})

	task.spawn(function()
		while task.wait(0.25) do
			if Library.Unloaded then
				break
			end



			if localfighter and not Library.Open and Config.triggerbot.enable then
				local Item = localfighter.EquippedItem

				if Item and Item.Info and Item.Info.Type == 'Gun' and Item.Name ~= EquippedItem then
					SelectedItemDropdown:Set(Item.Name)
				end
			end
		end
	end)
end

do -- Flick
	local FlickGroup = GeneralSide:Group('Flickbot')

	local FlickState = {
		enabled = false,
		autoshoot = true,
		speed = 0.1,
		fov = 180,
		wobble = true,
	}



	local ActiveConnection = nil

	local function StopMovement()
		if ActiveConnection then
			ActiveConnection:Disconnect()
			ActiveConnection = nil
		end
	end

	local function EaseOutExpo(t)
		return t == 1 and 1 or 1 - math.pow(2, -10 * t)
	end

	local function EaseInOutBack(t)
		local c1 = 1.70158
		local c2 = c1 * 1.525

		if t < 0.5 then
			return (math.pow(2 * t, 2) * ((c2 + 1) * 2 * t - c2)) / 2
		else
			return (math.pow(2 * t - 2, 2) * ((c2 + 1) * (2 * t - 2) + c2) + 2) / 2
		end
	end

	local function LerpAngle(a, b, t)
		local diff = ((b - a + math.pi) % (2 * math.pi)) - math.pi
		return a + diff * t
	end

	local function IsVisible(part, ignoreList)
		local origin = Camera.CFrame.Position
		local direction = part.Position - origin

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = ignoreList or {}

		local result = workspace:Raycast(origin, direction, rayParams)

		if not result then return true end

		return result.Instance:IsDescendantOf(part.Parent) or result.Instance == part
	end

	local function GetVelocity(rootPart)
		local vel = rootPart.AssemblyLinearVelocity
		return Vector3.new(vel.X, math.max(vel.Y, 0), vel.Z)
	end

	local function PredictPosition(headPart, rootPart, travelTime)
		local vel = GetVelocity(rootPart)
		local speed = vel.Magnitude

		if speed < 0.5 then
			return headPart.Position
		end

		local distToTarget = (headPart.Position - Camera.CFrame.Position).Magnitude
		local predictTime = math.clamp(travelTime or (distToTarget / 200), 0, 0.3)

		return headPart.Position + vel * predictTime
	end

	local MoveMouse; MoveMouse = function(targetFighter, headPartName, speed, isBack, onReach, ignoreList, savedAngles)
		StopMovement()

		local startPitch, startYaw = CameraController:GetRotationCFrame():ToOrientation()
		local returnPitch = savedAngles and savedAngles[1] or startPitch
		local returnYaw = savedAngles and savedAngles[2] or startYaw

		local wobbleSeeds = { math.random() * 100, math.random() * 100 }
		local step = 0
		local done = false
		local peaked = false

		ActiveConnection = RunService.RenderStepped:Connect(LPH_NO_VIRTUALIZE(function(dt)
			if done then return end

			step = step + dt
			local t = math.clamp(step / speed, 0, 1)
			local factor = isBack and EaseOutExpo(t) or EaseInOutBack(t)

			local targetPitch, targetYaw

			if isBack then
				targetPitch = returnPitch
				targetYaw = returnYaw
			else
				local headPart = targetFighter.Entity.Model:FindFirstChild(headPartName)
					or targetFighter.Entity.Model:FindFirstChild('Head')
				local rootPart = targetFighter.Entity.RootPart

				if not headPart or not rootPart then
					done = true
					StopMovement()
					return
				end

				local remainingTime = speed - step
				local predictedPos = PredictPosition(headPart, rootPart, remainingTime)
				local lookDir = predictedPos - Camera.CFrame.Position

				if lookDir.Magnitude < 0.01 then
					done = true
					StopMovement()
					return
				end

				local dynamicCFrame = CFrame.new(Vector3.new(), lookDir.Unit)
				targetPitch, targetYaw = dynamicCFrame:ToOrientation()
			end

			local wobbleStrength = math.sin(t * math.pi) * (isBack and 0.001 or 0.003)
			local wobblePitch = FlickState.wobble and math.sin(wobbleSeeds[1] + t * 12) * wobbleStrength or 0
			local wobbleYaw = FlickState.wobble and math.sin(wobbleSeeds[2] + t * 12) * wobbleStrength or 0

			local pitch = LerpAngle(startPitch, targetPitch, factor) + wobblePitch
			local yaw = LerpAngle(startYaw, targetYaw, factor) + wobbleYaw

			CameraController:MimicRotation(CFrame.fromOrientation(pitch, yaw, 0))

			if t >= 0.97 and not peaked and not isBack then
				peaked = true
				if onReach then
					onReach()
				end
			end

			if t >= 1 then
				done = true
				StopMovement()

				if not isBack then
					task.wait(0.03)
					MoveMouse(nil, nil, 0.35, true, nil, ignoreList, { returnPitch, returnYaw })
				end
			end
		end))
	end

	local function GetCurrentDuel()
		for _, v in next, DuelController.Objects do
			local fighters = v._client_fighters
			if fighters then
				for _, fighter in next, fighters do
					if fighter.Player == LocalPlayer then
						return v
					end
				end
			end
		end
	end

	local function GetClosestPlayer(ignoreList)
		local target, closestDist = nil, math.huge
		local duel = GetCurrentDuel()

		if not duel then return nil end

		local mousePos = UserInputService:GetMouseLocation()

		for _, fighter in next, duel._client_fighters do
			if fighter.Player == LocalPlayer then continue end
			if fighter.Player:GetAttribute('TeamID') == LocalPlayer:GetAttribute('TeamID') then continue end
			if not (fighter.Entity and fighter.Entity.RootPart) then continue end

			local humanoid = fighter.Entity.Model:FindFirstChildOfClass('Humanoid')
			if not humanoid or humanoid.Health <= 0 then continue end

			local headPart = fighter.Entity.Model:FindFirstChild('HitboxHead') or fighter.Entity.Model:FindFirstChild('Head')
			if not headPart then continue end

			if not IsVisible(headPart, ignoreList) then continue end

			local distToTarget = (headPart.Position - Camera.CFrame.Position).Magnitude
			if distToTarget < 3 then continue end

			local screenPos, onScreen = Camera:WorldToViewportPoint(fighter.Entity.RootPart.Position)
			if not onScreen then continue end

			local dist = (Vector2.new(screenPos.X, screenPos.Y) - mousePos).Magnitude
			if dist > FlickState.fov then continue end

			if dist < closestDist then
				closestDist = dist
				target = fighter
			end
		end

		return target
	end

	local DoFlick
	local Debounce = false
	local IgnoreList = { LocalPlayer.Character }

	DoFlick = function()
		if Debounce then return end

		local target = GetClosestPlayer(IgnoreList)
		if not target then return end

		local headPartName = target.Entity.Model:FindFirstChild('HitboxHead') and 'HitboxHead' or 'Head'
		local headPart = target.Entity.Model:FindFirstChild(headPartName)
		if not headPart then return end

		Debounce = true

		MoveMouse(target, headPartName, FlickState.speed, false, function()
			if not FlickState.autoshoot then return end

			task.spawn(function()
				local originalIdentity = getthreadidentity()
				setthreadidentity(2)
				localfighter:Input('StartShooting')
				setthreadidentity(originalIdentity)
			end)
		end, IgnoreList)

		task.delay(0.3, function()
			Debounce = false
		end)
	end

	-- UI (own groupbox next to Silent Aim / Aimbot / Triggerbot)
	local FlickEnable = FlickGroup:Toggle({
		Name = 'Enabled',
		Flag = 'flick_enabled',
		Default = false,
		Callback = function(State)
			FlickState.enabled = State
		end
	})

	FlickEnable:Keybind({
		Name = 'flick',
		Flag = 'flick_keybind',
		Mode = 'Hold',
		Callback = function(State)
			-- Mode: Hold fires callback(true) on press -> one flick per press
			if FlickState.enabled and State then
				DoFlick()
			end
		end
	})

	FlickGroup:Toggle({
		Name = 'AutoShoot',
		Flag = 'flick_autoshoot',
		Default = true,
		Callback = function(State)
			FlickState.autoshoot = State
		end
	})

	FlickGroup:Slider({
		Name = 'Flick Speed',
		Flag = 'flick_speed',
		Min = 0.05,
		Max = 0.5,
		Default = 0.1,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(New)
			FlickState.speed = New
		end
	})

	FlickGroup:Slider({
		Name = 'Flick Radius',
		Flag = 'flick_fov',
		Min = 10,
		Max = 500,
		Default = 180,
		Increment = 5,
		Suffix = ' px',
		Callback = function(New)
			FlickState.fov = New
		end
	})

	FlickGroup:Toggle({
		Name = 'Humanize',
		Flag = 'flick_wobble',
		Default = true,
		Callback = function(State)
			FlickState.wobble = State
		end
	})
end

do -- Ragebot
	local RageSection = Ragebot:Section({ Side = 'Left', Name = 'Ragebot' })

	local RageHeld = false

	local function Apply(State)
		Config.ragebot.enabled = State

		if State then
			DesyncController:Start()
			RagebotController:Start()
		else
			RagebotController:Stop()
			DesyncController:Stop()
		end
	end

	local EnableToggle = RageSection:Toggle({
		Name = 'enable',
		Flag = 'ragebot_enabled',
		Default = false,
		Callback = function(State)
			RageHeld = State

			Apply(State)
		end
	})

	EnableToggle:Keybind({
		Name = 'ragebot',
		Flag = 'ragebot_keybind',
		Mode = 'Toggle',
		Callback = function(State)
			Apply(RageHeld and State or false)
		end
	})

	RageSection:Dropdown({
		Name = 'attack mode',
		Flag = 'attack_mode_rage',
		Items = { 'gun', 'melee' },
		Multi = false,
		Default = 'gun',
		Callback = function(State)
			Config.ragebot.attack_mode = State
		end
	})

	RageSection:Dropdown({
		Name = 'ragebot method',
		Flag = 'ragebot_method',
		Items = { 'V1', 'V2' },
		Multi = false,
		Default = 'V2',
		Callback = function(State)
			Config.ragebot.method = State
		end
	})

	RageSection:Toggle({
		Name = 'void spam',
		Flag = 'ragebot_void_spam',
		Default = false,
		Callback = function(State)
			Config.ragebot.void_spam = State
			if State and RagebotController and RagebotController.active then
				RagebotController:MarkVoid()
				RagebotController.void_spam_phase = 'hide'
				RagebotController.void_spam_phase_end = tick() + math.clamp(Config.ragebot.void_spam_hide, 0.05, 1)
				RagebotController:VoidPhysics(CFrame.new(2^27, 2^27, 2^27))
			end
		end
	})

	RageSection:Slider({
		Name = 'void hide time',
		Flag = 'ragebot_void_hide',
		Min = 0.05,
		Max = 1,
		Default = 0.20,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(v)
			Config.ragebot.void_spam_hide = v
		end
	})

	RageSection:Slider({
		Name = 'void attack time',
		Flag = 'ragebot_void_attack',
		Min = 0.05,
		Max = 1,
		Default = 0.40,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(v)
			Config.ragebot.void_spam_attack = v
		end
	})

	RageSection:Slider({
		Name = 'void settle time',
		Flag = 'ragebot_void_settle',
		Min = 0,
		Max = 0.5,
		Default = 0,
		Increment = 0.01,
		Suffix = 's',
		Callback = function(v)
			Config.ragebot.void_spam_settle = v
		end
	})

	RageSection:Dropdown({
		Name = 'priority weapon',
		Flag = 'priority_weapon_rage',
		Items = { 'primary', 'secondary' },
		Multi = false,
		Default = 'primary',
		Callback = function(State)
			Config.ragebot.priority_weapon = State
			Config.ragebot.slot = State == 'secondary' and 2 or 1
		end
	})

	RageSection:Toggle({
		Name = 'swap weapon on empty',
		Flag = 'swap_weapon_on_empty_enable',
		Default = false,
		Callback = function(State)
			Config.ragebot.swap_on_empty = State
		end
	})

	RageSection:Dropdown({
		Name = 'swap when',
		Flag = 'swap_when_rage',
		Items = { 'ammo', 'ammo reserve' },
		Multi = false,
		Default = 'ammo reserve',
		Callback = function(State)
			Config.ragebot.swap_when = State
		end
	})

	RageSection:Toggle({
		Name = 'auto crouch',
		Flag = 'auto_crouch_yea',
		Default = false,
		Callback = function(State)
			Config.ragebot.auto_crouch = State
			RagebotController:ApplyAutoCrouch()
		end
	})

	RageSection:Toggle({
		Name = 'anti knife',
		Flag = 'ragebot_anti_knife',
		Default = false,
		Callback = function(State)
			Config.ragebot.anti_knife = State
		end
	})
end

do -- Visuals


    
	do -- Target HUD
		local TargetHUDPage = Visuals:SubPage('Target HUD')
		local TargetHUDSection = TargetHUDPage:Section({ Side = 'Left', Name = 'Target HUD' })

		local TargetHUD = {
			IconCache = {},
			UpdateClock = 0,
			ManipulationNext = 0,
			Manipulated = false,
			ManipulationTarget = nil
		}

		local HUDRegularFont = Font.new(
			'rbxasset://fonts/families/RobotoMono.json',
			Enum.FontWeight.Regular,
			Enum.FontStyle.Normal
		)
		local HUDBoldFont = Font.new(
			'rbxasset://fonts/families/RobotoMono.json',
			Enum.FontWeight.SemiBold,
			Enum.FontStyle.Normal
		)

		local function CreateText(Parent, Text, Position, Size, ThemeName, Bold, TextSize, Alignment)
			ThemeName = ThemeName or 'Text'

			return Library:Create('TextLabel', {
				Name = '\0',
				Parent = Parent,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = Position,
				Size = Size,
				FontFace = Bold and HUDBoldFont or HUDRegularFont,
				Text = Text,
				TextColor3 = Library.Theme[ThemeName],
				TextSize = TextSize or Library.FontSize,
				TextXAlignment = Alignment or Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Center,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 25
			}):AddToTheme({ TextColor3 = ThemeName })
		end

		local function CreateSourceText(Parent, Text, Position, Size, ThemeName, TextSize, Alignment)
			ThemeName = ThemeName or 'Text'

			return Library:Create('TextLabel', {
				Name = '\0',
				Parent = Parent,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = Position,
				Size = Size,
				Font = Enum.Font.SourceSans,
				Text = Text,
				TextColor3 = Library.Theme[ThemeName],
				TextSize = TextSize or 14,
				TextXAlignment = Alignment or Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Bottom,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 25
			}):AddToTheme({ TextColor3 = ThemeName })
		end

		local function AddStroke(Parent, ThemeName, Offset)
			return Library:Create('UIStroke', {
				Name = '\0',
				Parent = Parent,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
				LineJoinMode = Enum.LineJoinMode.Miter,
				Color = Library.Theme[ThemeName],
				BorderOffset = UDim.new(0, Offset or 0)
			}):AddToTheme({ Color = ThemeName })
		end

		local function CreateBox(Parent, Position, Size, ThemeName)
			ThemeName = ThemeName or 'Inline'

			local Box = Library:Create('Frame', {
				Name = '\0',
				Parent = Parent,
				BackgroundColor3 = Library.Theme[ThemeName],
				BorderSizePixel = 0,
				Position = Position,
				Size = Size,
				ZIndex = 22
			}):AddToTheme({ BackgroundColor3 = ThemeName })

			AddStroke(Box.Instance, 'Outline 1', 0)
			return Box
		end

		TargetHUD.Root = Library:Create('Frame', {
			Name = '\0',
			Parent = Library.Holder.Instance,
			Active = true,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 54),
			Size = UDim2.fromOffset(528, 190),
			BackgroundColor3 = Library.Theme.Background,
			BorderSizePixel = 0,
			ClipsDescendants = false,
			Visible = false,
			ZIndex = 20
		}):AddToTheme({ BackgroundColor3 = 'Background' })

		TargetHUD.DragHandle = Library:Create('TextButton', {
			Name = '\0',
			Parent = TargetHUD.Root.Instance,
			Active = true,
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Text = '',
			Size = UDim2.fromScale(1, 1),
			ZIndex = 50
		})

		do
			local Dragging = false
			local DragInput = nil
			local DragStart = nil
			local StartPosition = nil

			TargetHUD.DragHandle:Connect('InputBegan', function(Input)
				if Input.UserInputType ~= Enum.UserInputType.MouseButton1 and Input.UserInputType ~= Enum.UserInputType.Touch then
					return
				end

				Dragging = true
				DragInput = Input
				DragStart = Input.Position
				StartPosition = TargetHUD.Root.Instance.Position
			end)

			Library:Connect(UserInput.InputChanged, LPH_NO_VIRTUALIZE(function(Input)
				if not Dragging then
					return
				end

				if DragInput.UserInputType == Enum.UserInputType.Touch then
					if Input ~= DragInput then
						return
					end
				elseif Input.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end

				local Delta = Input.Position - DragStart

				TargetHUD.Root.Instance.Position = UDim2.new(
					StartPosition.X.Scale,
					StartPosition.X.Offset + Delta.X,
					StartPosition.Y.Scale,
					StartPosition.Y.Offset + Delta.Y
				)
			end))

			Library:Connect(UserInput.InputEnded, function(Input)
				if Input == DragInput or (DragInput and DragInput.UserInputType == Enum.UserInputType.MouseButton1 and Input.UserInputType == Enum.UserInputType.MouseButton1) then
					Dragging = false
					DragInput = nil
				end
			end)
		end

		for _, Border in {
			{ 'Outline 1', 0 },
			{ 'Outline 3', 1 },
			{ 'Outline 2', 2 },
			{ 'Outline 4', 3 }
		} do
			AddStroke(TargetHUD.Root.Instance, Border[1], Border[2])
		end

		local Body = Library:Create('Frame', {
			Name = '\0',
			Parent = TargetHUD.Root.Instance,
			BackgroundColor3 = Library.Theme.Inline,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.new(1, -20, 1, -20),
			ZIndex = 21
		}):AddToTheme({ BackgroundColor3 = 'Inline' })

		AddStroke(Body.Instance, 'Outline 1', 0)
		AddStroke(Body.Instance, 'Outline 3', 1)

		local Content = Library:Create('Frame', {
			Name = '\0',
			Parent = Body.Instance,
			BackgroundColor3 = Library.Theme.Content,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(9, 9),
			Size = UDim2.new(1, -18, 1, -18),
			ZIndex = 22
		}):AddToTheme({ BackgroundColor3 = 'Content' })

		AddStroke(Content.Instance, 'Outline 4', 0)

		Library:Create('Frame', {
			Name = '\0',
			Parent = TargetHUD.Root.Instance,
			BackgroundColor3 = Library.Theme.Accent,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(0, 1, 1, 0),
			ZIndex = 26
		}):AddToTheme({ BackgroundColor3 = 'Accent' })

		local WeaponSlot = Library:Create('Frame', {
			Name = '\0',
			Parent = Content.Instance,
			BackgroundColor3 = Library.Theme.Content,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(60, 60),
			ZIndex = 22
		}):AddToTheme({ BackgroundColor3 = 'Content' })

		Library:Create('UICorner', {
			Name = '\0',
			Parent = WeaponSlot.Instance,
			CornerRadius = UDim.new(0, 4)
		})

		Library:Create('UIStroke', {
			Name = '\0',
			Parent = WeaponSlot.Instance,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			BorderStrokePosition = Enum.BorderStrokePosition.Inner,
			Color = Library.Theme['Outline 1']
		}):AddToTheme({ Color = 'Outline 1' })

		TargetHUD.WeaponIcon = Library:Create('ImageLabel', {
			Name = '\0',
			Parent = WeaponSlot.Instance,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.5, 1.5),
			Image = '',
			ImageColor3 = Color3.new(1, 1, 1),
			ImageTransparency = 0,
			ScaleType = Enum.ScaleType.Fit,
			Visible = false,
			ZIndex = 24
		})

		TargetHUD.WeaponPlaceholder = CreateSourceText(
			WeaponSlot.Instance,
			'?',
			UDim2.fromScale(0, 0),
			UDim2.fromScale(1, 1),
			'Inactive Text',
			16,
			Enum.TextXAlignment.Center
		)
		TargetHUD.WeaponPlaceholder.Instance.TextYAlignment = Enum.TextYAlignment.Center

		local Center = Library:Create('Frame', {
			Name = '\0',
			Parent = Content.Instance,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(94, 10),
			Size = UDim2.new(1, -106, 1, -18),
			ZIndex = 23
		})

		TargetHUD.TargetName = CreateText(
			Center.Instance,
			'无目标',
			UDim2.fromOffset(0, 0),
			UDim2.new(1, -104, 0, 19),
			'Text',
			false,
			16
		)

		TargetHUD.TargetUsername = CreateText(
			Center.Instance,
			'等待目标',
			UDim2.fromOffset(0, 18),
			UDim2.new(1, 0, 0, 13),
			'Inactive Text',
			false,
			11
		)

		TargetHUD.Stats = Library:Create('Frame', {
			Parent = Center.Instance,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 31),
			Size = UDim2.new(1, 0, 0, 14),
			ZIndex = 25
		})

		Library:Create('UIListLayout', {
			Name = '\0',
			Parent = TargetHUD.Stats.Instance,
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Left,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder
		})

		local function CreateStat(Key, Order)
			local Stat = Library:Create('Frame', {
				Name = '\0',
				Parent = TargetHUD.Stats.Instance,
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				LayoutOrder = Order,
				Size = UDim2.fromOffset(0, 14),
				ZIndex = 25
			})

			Library:Create('UIListLayout', {
				Name = '\0',
				Parent = Stat.Instance,
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6)
			})

			Library:Create('TextLabel', {
				Name = '\0',
				Parent = Stat.Instance,
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Font = Enum.Font.SourceSans,
				Size = UDim2.new(0, 0, 1, 0),
				Text = Key,
				TextColor3 = Color3.fromRGB(118, 117, 119),
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Bottom,
				ZIndex = 25
			})

			local Value = Library:Create('TextLabel', {
				Name = '\0',
				Parent = Stat.Instance,
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Font = Enum.Font.SourceSans,
				Size = UDim2.new(0, 0, 1, 0),
				Text = '',
				TextColor3 = Library.Theme.Accent,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Bottom,
				ZIndex = 25
			}):AddToTheme({ TextColor3 = 'Accent' })

			return {
				Instance = Stat.Instance,
				Value = Value
			}
		end

		TargetHUD.LevelStat = CreateStat('等级', 1)
		TargetHUD.StreakStat = CreateStat('连胜', 2)
		TargetHUD.DeviceStat = CreateStat('设备', 3)
		TargetHUD.ManipulatedStat = CreateStat('可操控', 4)
		TargetHUD.ManipulatedStat.Instance.Visible = false

		Library:Create('Frame', {
			Name = '\0',
			Parent = Center.Instance,
			BackgroundColor3 = Library.Theme['Outline 1'],
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 51),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 24
		}):AddToTheme({ BackgroundColor3 = 'Outline 1' })

		CreateSourceText(
			Center.Instance,
			'武器',
			UDim2.fromOffset(0, 57),
			UDim2.fromOffset(55, 15),
			'Inactive Text',
			13
		)

		TargetHUD.WeaponName = CreateSourceText(
			Center.Instance,
			'徒手',
			UDim2.fromOffset(58, 57),
			UDim2.new(1, -58, 0, 15),
			'Text',
			13,
			Enum.TextXAlignment.Right
		)

		CreateSourceText(
			Center.Instance,
			'弹药',
			UDim2.fromOffset(0, 73),
			UDim2.fromOffset(55, 15),
			'Inactive Text',
			13
		)

		TargetHUD.AmmoText = CreateSourceText(
			Center.Instance,
			'???',
			UDim2.new(1, -100, 0, 73),
			UDim2.fromOffset(100, 15),
			'Text',
			13,
			Enum.TextXAlignment.Right
		)

		CreateSourceText(
			Center.Instance,
			'生命',
			UDim2.fromOffset(0, 89),
			UDim2.fromOffset(55, 15),
			'Inactive Text',
			13
		)

		TargetHUD.HealthText = CreateSourceText(
			Center.Instance,
			'0 / 0',
			UDim2.new(0.72, -100, 0, 89),
			UDim2.fromOffset(100, 15),
			'Text',
			13,
			Enum.TextXAlignment.Right
		)

		local HealthBar = Library:Create('Frame', {
			Name = '\0',
			Parent = Center.Instance,
			BackgroundColor3 = Library.Theme['Outline 1'],
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 108),
			Size = UDim2.new(0.72, 0, 0, 2),
			ZIndex = 24
		}):AddToTheme({ BackgroundColor3 = 'Outline 1' })

		TargetHUD.HealthFill = Library:Create('Frame', {
			Name = '\0',
			Parent = HealthBar.Instance,
			BackgroundColor3 = Library.Theme.Accent,
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 1, 0),
			ZIndex = 25
		}):AddToTheme({ BackgroundColor3 = 'Accent' })

		local function SetText(Item, Value)
			Value = tostring(Value)

			if Item.Instance.Text ~= Value then
				Item.Instance.Text = Value
			end
		end

		local function GetDeviceName(Fighter)
			if not Fighter or type(Fighter.Get) ~= 'function' then
				return '未知'
			end

			local Success, Controls = pcall(Fighter.Get, Fighter, 'Controls')

			if not Success then
				return '未知'
			end

			local Names = {
				MouseKeyboard = 'PC',
				Touch = '移动端',
				Gamepad = '主机'
			}

			return Names[Controls] or string.lower(tostring(Controls or '未知'))
		end

		local function GetAmmoText(EquippedItem)
			if not EquippedItem or type(EquippedItem.Get) ~= 'function' then
				return '???'
			end

			local Success, Ammo = pcall(EquippedItem.Get, EquippedItem, 'Ammo')
			local Info = EquippedItem.Info
			local MaxAmmo = type(Info) == 'table' and Info.MaxAmmo or nil

			if not Success or Ammo == nil then
				return '???'
			end

			if MaxAmmo ~= nil then
				return tostring(Ammo) .. ' / ' .. tostring(MaxAmmo)
			end

			return tostring(Ammo)
		end

		local function GetWeaponIcon(WeaponName, EquippedItem)
			local Cached = TargetHUD.IconCache[WeaponName]

			if Cached ~= nil then
				return Cached
			end

			local Image = ''
			local Sources = {
				ItemLibrary.ViewModels and ItemLibrary.ViewModels[WeaponName] or nil,
				ItemLibrary.Items and ItemLibrary.Items[WeaponName] or nil,
				type(EquippedItem) == 'table' and EquippedItem.Info or nil
			}

			for _, Source in Sources do
				if type(Source) == 'table' then
					Image = Source.ImageHighResolution or Source.Image or Source.Icon or ''

					if Image ~= '' then
						break
					end
				end
			end

			TargetHUD.IconCache[WeaponName] = Image
			return Image
		end

		function TargetHUD:SetVisible(State)
			if self.Root.Instance.Visible ~= State then
				self.Root.Instance.Visible = State
			end
		end

		function TargetHUD:Render(Target)
			local Character = Target and Target.Character
			local Humanoid = Character and Character:FindFirstChildWhichIsA('Humanoid')

			if not Humanoid or Humanoid.Health <= 0 then
				self:SetVisible(false)
				return
			end

			local Success, Fighter = pcall(FighterController.GetFighter, FighterController, Target)

			if not Success then
				Fighter = nil
			end

			local EquippedItem = Fighter and Fighter.EquippedItem

			if not EquippedItem and Fighter and type(Fighter.Get) == 'function' then
				local ItemSuccess, Item = pcall(Fighter.Get, Fighter, 'EquippedItem')

				if ItemSuccess then
					EquippedItem = Item
				end
			end

			local WeaponName = EquippedItem
				and (EquippedItem.Name or (type(EquippedItem.Info) == 'table' and EquippedItem.Info.Name))
				or '徒手'
			local WeaponIcon = GetWeaponIcon(WeaponName, EquippedItem)
			local Health = math.max(Humanoid.Health, 0)
			local MaxHealth = math.max(Humanoid.MaxHealth, 1)
			local HealthAlpha = math.clamp(Health / MaxHealth, 0, 1)
			local Level = Target:GetAttribute('Level') or '--'
			local Streak = Target:GetAttribute('StatisticDuelsWinStreak') or 0
			local Device = GetDeviceName(Fighter)
			local AmmoText = GetAmmoText(EquippedItem)
			local ShowManipulation = Config.silent_aim.enable
				and Config.silent_aim.manipulation
			SetText(self.TargetName, Target.DisplayName ~= '' and Target.DisplayName or Target.Name)
			SetText(self.TargetUsername, '@' .. Target.Name)
			SetText(self.WeaponName, WeaponName)
			SetText(self.AmmoText, AmmoText)
			SetText(self.HealthText, string.format('%d / %d', math.floor(Health + 0.5), math.floor(MaxHealth + 0.5)))
			SetText(self.LevelStat.Value, Level)
			SetText(self.StreakStat.Value, Streak)
			SetText(self.DeviceStat.Value, Device)
			self.ManipulatedStat.Instance.Visible = ShowManipulation

			if ShowManipulation then
				local Now = os.clock()

				if self.ManipulationTarget ~= Target then
					self.ManipulationTarget = Target
					self.ManipulationNext = 0
				end

				if Now >= self.ManipulationNext then
					self.ManipulationNext = Now + 0.2

					local HitPart = Character:FindFirstChild('HitboxHead')
						or Character:FindFirstChild('Head')
						or Character:FindFirstChild('HumanoidRootPart')
					local LocalFighter = FighterController.LocalFighter
					local LocalItem = LocalFighter and LocalFighter.EquippedItem
					local Allowed = false

					if HitPart then
						local CheckSuccess, Result = pcall(
							CalculateManipulation,
							origin:getorigin(),
							HitPart.Position,
							Character,
							LocalItem
						)

						Allowed = CheckSuccess and Result or false
					end

					self.Manipulated = Allowed
				end

				SetText(self.ManipulatedStat.Value, self.Manipulated)
			else
				self.ManipulationTarget = nil
				self.ManipulationNext = 0
				self.Manipulated = false
			end

			if self.HealthFill.Instance.Size.X.Scale ~= HealthAlpha then
				self.HealthFill.Instance.Size = UDim2.new(HealthAlpha, 0, 1, 0)
			end

			if WeaponIcon ~= '' then
				if self.WeaponIcon.Instance.Image ~= WeaponIcon then
					self.WeaponIcon.Instance.Image = WeaponIcon
				end

				self.WeaponIcon.Instance.Size = UDim2.fromScale(1.5, 1.5)
				self.WeaponIcon.Instance.ImageColor3 = Color3.new(1, 1, 1)
				self.WeaponIcon.Instance.Visible = true
				self.WeaponPlaceholder.Instance.Visible = false
			else
				self.WeaponIcon.Instance.Image = ''
				self.WeaponIcon.Instance.Visible = false
				self.WeaponPlaceholder.Instance.Visible = true
			end
			self:SetVisible(true)
		end

		TargetHUDSection:Toggle({
			Name = 'Enabled',
			Flag = 'target_hud_enabled',
			Default = false,
			Callback = function(State)
				Config.target_hud.enabled = State

				if not State then
					TargetHUD:SetVisible(false)
				end
			end
		})

		TargetHUDSection:Dropdown({
			Name = 'Target Method',
			Flag = 'target_hud_method',
			Items = { 'Aimbot', 'Silent Aim' },
			Multi = false,
			Default = 'Aimbot',
			Callback = function(Value)
				Config.target_hud.method = Value == 'Silent Aim' and 'Silent Aim' or 'Aimbot'
				TargetHUD:SetVisible(false)
			end
		})

		Library:Connect(RunService.Heartbeat, LPH_NO_VIRTUALIZE(function(DeltaTime)
			if not Config.target_hud.enabled then
				TargetHUD:SetVisible(false)
				return
			end

			TargetHUD.UpdateClock += DeltaTime

			if TargetHUD.UpdateClock < 0.08 then
				return
			end

			TargetHUD.UpdateClock = 0

			local Settings = Config.target_hud.method == 'Silent Aim'
				and Config.silent_aim
				or Config.aimbot

			if not Settings.enable then
				TargetHUD:SetVisible(false)
				return
			end

			local Success, Target = pcall(Targeting.GetClosest, Targeting, Settings)

			if Success and Target then
				TargetHUD:Render(Target)
			else
				TargetHUD:SetVisible(false)
			end
		end))
	end

    	do -- ESP
		local ESPPage = Visuals:SubPage('ESP')

		local ESPSection = ESPPage:Section({ Side = 'Left', Name = 'General' })

		local API = typeof(getgenv().boundingboxesp) == 'table' and getgenv().boundingboxesp or nil

		local function Set(Key, Value)
			local Engine = typeof(getgenv().boundingboxesp) == 'table' and getgenv().boundingboxesp or API
			if Engine and Engine.set then
				Engine.set(Key, Value)
			end
		end

		if not API and not (typeof(getgenv().boundingboxesp) == 'table') then
			ESPSection:Label('esp engine not loaded')
		end

		ESPSection:Toggle({
			Name = 'Enabled',
			Flag = 'esp_enabled',
			Default = false,
			Callback = function(State)
				Set('enabled', State)
			end
		})

		local Elements = {
			{ 'Box', 'box', 'box', false, Color3.fromRGB(120, 145, 255), Color3.fromRGB(120, 145, 255), true, 'Box Outline' },
			{ 'Box Fill', 'fill', 'fill', false, Color3.fromRGB(110, 140, 255), Color3.fromRGB(255, 255, 255), false, 'Box Fill' },
			{ 'Name', 'name', 'name', false, Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 255, 255), true, 'Name' },
			{ 'Health Bar', 'health_bar', 'health', false, Color3.fromRGB(110, 140, 255), Color3.fromRGB(255, 255, 255), true, 'Health Bar' },
			{ 'Shimmer', 'shimmer', 'shimmer', false, Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 255, 255), nil, 'Shimmer' },
			{ 'Weapon Name', 'weapon_name', 'weapon_name', false, Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 255, 255), false, 'Weapon Name' },
			{ 'Ammo', 'weapon_ammo', 'weapon_ammo', false, Color3.fromRGB(110, 140, 255), Color3.fromRGB(255, 255, 255), false, 'Ammo' },
			{ 'Reloading', 'weapon_reload', 'weapon_reload', false, Color3.fromRGB(150, 150, 150), Color3.fromRGB(255, 255, 255), false, 'Reloading' }
		}

		for Index, Entry in next, Elements do
			local Name, Flag, Key, Default = Entry[1], Entry[2], Entry[3], Entry[4]
			local FirstColor, SecondColor, Animate, Title = Entry[5], Entry[6], Entry[7], Entry[8]

			local Switch = ESPSection:Toggle({
				Name = Name,
				Flag = 'esp_' .. Flag,
				Default = Default,
				Callback = function(State)
					Set(Flag, State)
				end
			})

			Switch:Colorpicker({
				Flag = 'esp_' .. Key .. '_color',
				Default = FirstColor,
				Callback = function(State)
					Set(Key .. '_color', State)
				end
			})

			Switch:Colorpicker({
				Flag = 'esp_' .. Key .. '_color2',
				Default = SecondColor,
				Callback = function(State)
					Set(Key .. '_color2', State)
				end
			})

			local Height = Animate ~= nil and 117 or 63
			local Panel = ESPPage:Section({ Side = 'Right', Name = Title, Size = Height })

			if Animate ~= nil then
				Panel:Toggle({
					Name = 'Animate',
					Flag = 'esp_' .. Key .. '_animate',
					Default = Animate,
					Callback = function(State)
						Set(Key .. '_animate', State)
					end
				})

				Panel:Slider({
					Name = 'Animate Speed',
					Flag = 'esp_' .. Key .. '_speed',
					Min = 0,
					Max = 3,
					Default = 0.5,
					Increment = 0.01,
					Suffix = 'x',
					Callback = function(New)
						Set(Key .. '_speed', New)
					end
				})
			end

			Panel:Slider({
				Name = 'Transparency',
				Flag = 'esp_' .. Key .. '_transparency',
				Min = 0,
				Max = 1,
				Default = Key == 'fill' and 0.75 or 0,
				Increment = 0.01,
				Callback = function(New)
					Set(Key .. '_transparency', New)
				end
			})
		end

		ESPSection:Dropdown({
			Name = 'Font',
			Flag = 'esp_font',
			Items = getgenv().font_indexes,
			Default = 'ProggyClean',
			Callback = function(v)
				Set('font', v)
			end
		})

		table.insert(Library.OnUnload, function()
			if API then
				Set('enabled', false)

				if API.cleanup then
					pcall(API.cleanup)
				end
			end
		end)
	end


	do -- Utility ESP
		local UtilityESPPage = Visuals:SubPage('Utility ESP')

		local utility_esp_selection = UtilityESPPage:Section({ Side = 'Left', Name = 'Utility ESP' })

		utility_esp_selection:Toggle({
			Name = 'Enabled',
			Flag = 'utility_esp_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.enable = v
			end
		})

		utility_esp_selection:Toggle({
			Name = 'Name',
			Flag = 'thrower_esp_name_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.name = v
			end
		}):Colorpicker({
			Name = 'Name Color',
			Flag = 'thrower_esp_name_color',
			Default = Color3.fromRGB(255, 255, 255),
			Callback = function(v)
				getgenv().eteritum.thrower_esp.name_color = v
			end
		})

		utility_esp_selection:Slider({
			Name = 'Name Size',
			Flag = 'thrower_esp_name_size',
			Min = 6,
			Max = 20,
			Default = 14,
			Increment = 0.1,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.name_size = v
			end
		})

		utility_esp_selection:Toggle({
			Name = 'Distance',
			Flag = 'thrower_esp_distance_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.distance = v
			end
		}):Colorpicker({
			Name = 'Distance Color',
			Flag = 'thrower_esp_distance_color',
			Default = Color3.fromRGB(255, 255, 255),
			Callback = function(v)
				getgenv().eteritum.thrower_esp.distance_color = v
			end
		})

		utility_esp_selection:Slider({
			Name = 'Distance Size',
			Flag = 'thrower_esp_distance_size',
			Min = 6,
			Max = 20,
			Default = 14,
			Increment = 0.1,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.distance_size = v
			end
		})

		utility_esp_selection:Toggle({
			Name = 'Image',
			Flag = 'thrower_esp_image_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.thrower_esp.image = v
			end
		})

		utility_esp_selection:Dropdown({
			Name = 'Utility Whitelist',
			Flag = 'utility_whitelist',
			Items = {'Grenade', 'Flashbang', 'Molotov', 'Satchel', 'Smoke Grenade', 'Subspace Tripmine'},
			Multi = true,
			Default = {},
			Callback = function(v)
				local converted = {}

				if type(v) == "table" then
					for key, value in next, v do
						if type(key) == "string" and value == true then
							converted[key] = true
						elseif type(key) == "number" and type(value) == "string" then
							converted[value] = true
						end
					end
				end

				getgenv().eteritum.thrower_esp.thrower_select = converted
			end
		})

		utility_esp_selection:Dropdown({
			Name = 'Font',
			Flag = 'thrower_esp_font',
			Items = getgenv().font_indexes,
			Default = 'ProggyTiny',
			Callback = function(v)
				getgenv().eteritum.thrower_esp.font = v;
			end
		})
	end



local LightingProperties = {
    'Ambient',
    'Brightness',
    'ClockTime',
    'ColorShift_Bottom',
    'ColorShift_Top',
    'EnvironmentDiffuseScale',
    'EnvironmentSpecularScale',
    'ExposureCompensation',
    'FogColor',
    'FogEnd',
    'FogStart',
    'GlobalShadows',
    'OutdoorAmbient',
    'ShadowSoftness',
    'Technology'
}

local EffectOrder = { 'bloom', 'blur', 'colorcorrection', 'depthoffield', 'sunrays' }

local EffectClasses = {
    bloom = 'BloomEffect',
    blur = 'BlurEffect',
    colorcorrection = 'ColorCorrectionEffect',
    depthoffield = 'DepthOfFieldEffect',
    sunrays = 'SunRaysEffect'
}

local EffectNames = {
    bloom = 'Bloom',
    blur = 'Blur',
    colorcorrection = 'Color Correction',
    depthoffield = 'Depth Of Field',
    sunrays = 'Sun Rays'
}

local PropertyOrder = {
    bloom = { 'Intensity', 'Size', 'Threshold' },
    blur = { 'Size' },
    colorcorrection = { 'Brightness', 'Contrast', 'Saturation', 'TintColor' },
    depthoffield = { 'FocusDistance', 'InFocusRadius', 'FarIntensity', 'NearIntensity' },
    sunrays = { 'Intensity' }
}

local LightingValues = {}
local ActiveModulations = {}

local function RefreshLightingValues()
    for _, Property in next, LightingProperties do
        LightingValues[Property] = Lighting[Property]
    end
end

local function ReapplyModulations()
    for Property, Entry in next, ActiveModulations do
        if Entry.Enabled then
            Lighting[Property] = Entry.Value
        end
    end
end

RefreshLightingValues()

local EffectObjects = {}

for Index, Key in next, EffectOrder do
    local Entry = Config.world.effects[Key]

    if Entry and Entry.Value then
        local Object = Instance.new(EffectClasses[Key])

        for Property, Value in next, Entry.Value do
            Object[Property] = Value
        end

        EffectObjects[Key] = Object
    end
end

table.insert(Library.OnUnload, function()
    for Key, Object in next, EffectObjects do
        Object:Destroy()
    end

    for Property, Value in next, LightingValues do
        Lighting[Property] = Value
    end
end)

local function FormatName(Name)
    return (string.gsub(string.gsub(Name, '(%l)(%u)', '%1 %2'), '_', ' '))
end

local function NumberRange(Property)
    if Property == 'ClockTime' then
        return 0, 24
    elseif Property == 'FogStart' or Property == 'FarIntensity' or Property == 'InFocusRadius' or Property == 'FocusDistance' or Property == 'NearIntensity' then
        return 0, 150
    elseif Property == 'FogEnd' then
        return 0, 500
    elseif Property == 'Size' then
        return 0, 24
    end

    return -2, 2
end


local __SetLighting = LightingController.SetLighting; LightingController.SetLighting = function(Self, ...)
    local Identity = getthreadidentity()

    setthreadidentity(8)

    for Property in next, ActiveModulations do
        Lighting[Property] = LightingValues[Property]
    end

    setthreadidentity(Identity)

    local Result = table.pack(__SetLighting(Self, ...))

    setthreadidentity(8)

    RefreshLightingValues()
    ReapplyModulations()

    for Key, Object in next, EffectObjects do
        local Entry = Config.world.effects[Key]
        if Entry and Entry.Enabled then
            Object.Parent = Lighting
            Object.Enabled = true
        end
    end

    setthreadidentity(Identity)

    return table.unpack(Result, 1, Result.n)
end

table.insert(Library.OnUnload, function()
    LightingController.SetLighting = __SetLighting
end)

do
    local WorldPage = Visuals:SubPage('World')

    local PropertiesSection = WorldPage:Section({ Side = 'Left', Name = 'Properties' })
    local EffectsSection = WorldPage:Section({ Side = 'Right', Name = 'Effects', Size = 232 })
    local WeatherSection = WorldPage:Section({ Side = 'Right', Name = 'Weather' })

    for Index, Property in next, LightingProperties do
        local Value = LightingValues[Property]
        local Key = string.lower(Property)
        local Entry = Config.world.modulation[Key]

        if Entry then
            local Switch = PropertiesSection:Toggle({
                Name = FormatName(Property),
                Flag = 'world_' .. Key .. '_enabled',
                Default = Value == true,
                Callback = function(State)
                    Entry.Enabled = State

                    if State then
                        ActiveModulations[Property] = Entry
                    else
                        ActiveModulations[Property] = nil
                    end

                    if typeof(LightingValues[Property]) == 'boolean' then
                        Lighting[Property] = State
                    elseif State then
                        Lighting[Property] = Entry.Value
                    else
                        Lighting[Property] = LightingValues[Property]
                    end
                end
            })

            if typeof(Value) == 'number' then
                local Min, Max = NumberRange(Property)

                PropertiesSection:Slider({
                    Name = 'Amount',
                    Flag = Key .. '_value',
                    Min = Min,
                    Max = Max,
                    Default = Value,
                    Increment = 0.01,
                    Callback = function(New)
                        Entry.Value = New

                        if Entry.Enabled then
                            Lighting[Property] = New
                        end
                    end
                })
            elseif typeof(Value) == 'Color3' then
                Switch:Colorpicker({
                    Flag = Key .. '_value',
                    Default = Entry.Value,
                    Callback = function(New)
                        Entry.Value = New

                        if Entry.Enabled then
                            Lighting[Property] = New
                        end
                    end
                })
            elseif typeof(Value) == 'EnumItem' then
                local Items = {}

                for _, Item in next, Value.EnumType:GetEnumItems() do
                    table.insert(Items, Item.Name)
                end

                PropertiesSection:Dropdown({
                    Name = 'Selected',
                    Flag = Key .. '_value',
                    Items = Items,
                    Multi = false,
                    Default = Value.Name,
                    Callback = function(New)
                        if not New then return end

                        Entry.Value = Value.EnumType[New]

                        if Entry.Enabled then
                            Lighting[Property] = Entry.Value
                        end
                    end
                })
            end
        end
    end

    PropertiesSection:Toggle({
        Name = 'Skybox',
        Flag = 'world_skybox_enabled',
        Default = false,
        Callback = function(State)
            Config.world.skybox.enabled = State
            SkyboxChanger:update()
        end
    })

    PropertiesSection:Dropdown({
        Name = 'Skybox Selected',
        Flag = 'world_skybox_selected',
        Items = SkyboxChanger:getSkyboxList(),
        Multi = false,
        Default = 'Deep Space',
        Callback = function(State)
            Config.world.skybox.selected = State
            SkyboxChanger:update()
        end
    })

    local AtmosphereToggle = PropertiesSection:Toggle({
        Name = 'Atmosphere',
        Flag = 'world_atmosphere_enabled',
        Default = false,
        Callback = function(State)
            Config.world.atmosphere.enabled = State
            AtmosphereChanger:update()
        end
    })

    AtmosphereToggle:Colorpicker({
        Flag = 'world_atmosphere_color',
        Default = Color3.fromRGB(199, 170, 107),
        Callback = function(State)
            Config.world.atmosphere.color = State
            AtmosphereChanger:update()
        end
    })

    AtmosphereToggle:Colorpicker({
        Flag = 'world_atmosphere_decay',
        Default = Color3.fromRGB(106, 112, 125),
        Callback = function(State)
            Config.world.atmosphere.decay = State
            AtmosphereChanger:update()
        end
    })

    local AtmosphereSliders = {
        { 'Atmosphere Density', 'density', 0, 1, 0.395, 0.001 },
        { 'Atmosphere Offset', 'offset', 0, 1, 0.25, 0.01 },
        { 'Atmosphere Glare', 'glare', 0, 1, 0, 0.01 },
        { 'Atmosphere Haze', 'haze', 0, 4, 0, 0.01 },
    }

    for Index, Entry in next, AtmosphereSliders do
        local Name, Field, Min, Max, Default, Increment = Entry[1], Entry[2], Entry[3], Entry[4], Entry[5], Entry[6]

        PropertiesSection:Slider({
            Name = Name,
            Flag = 'world_atmosphere_' .. Field,
            Min = Min,
            Max = Max,
            Default = Default,
            Increment = Increment,
            Callback = function(New)
                Config.world.atmosphere[Field] = New
                AtmosphereChanger:update()
            end
        })
    end

    for Index, Key in next, EffectOrder do
        local Entry = Config.world.effects[Key]
        local Object = EffectObjects[Key]

        if Entry and Object then
            local Switch = EffectsSection:Toggle({
                Name = EffectNames[Key],
                Flag = 'world_' .. Key .. '_enabled',
                Default = Entry.Enabled,
                Callback = function(State)
                    Entry.Enabled = State

                    if State then
                        Object.Parent = Lighting
                        Object.Enabled = true
                    else
                        Object.Parent = nil
                    end
                end
            })

            for _, Property in next, PropertyOrder[Key] do
                local Value = Entry.Value[Property]

                if typeof(Value) == 'number' then
                    local Min, Max = NumberRange(Property)

                    EffectsSection:Slider({
                        Name = Property,
                        Flag = Key .. Property .. '_value',
                        Min = Min,
                        Max = Max,
                        Default = Value,
                        Increment = 0.01,
                        Callback = function(New)
                            Entry.Value[Property] = New

                            if Entry.Enabled then
                                Object[Property] = New
                            end
                        end
                    })
                elseif typeof(Value) == 'Color3' then
                    Switch:Colorpicker({
                        Flag = Key .. Property .. '_value',
                        Default = Value,
                        Callback = function(New)
                            Entry.Value[Property] = New

                            if Entry.Enabled then
                                Object[Property] = New
                            end
                        end
                    })
                end
            end
        end
    end

    WeatherSection:Toggle({
        Name = 'Enabled',
        Flag = 'weather_enabled',
        Default = false,
        Callback = function(State)
            Config.world.weather.enable = State

            if State then
                WeatherChanger:Start()
            else
                WeatherChanger:Stop()
            end
        end
    })

    WeatherSection:Dropdown({
        Name = 'Selected',
        Flag = 'weather_selected',
        Items = { 'Snow', 'Rain' },
        Multi = true,
        Default = { 'Snow' },
        Callback = function(State)
            Config.world.weather.selected = ToList(State)
        end
    })

    WeatherSection:Slider({
        Name = 'Rate',
        Flag = 'weather_rate',
        Min = 50,
        Max = 1000,
        Default = 200,
        Increment = 1,
        Callback = function(New)
            Config.world.weather.rate = New
        end
    })

    WeatherSection:Slider({
        Name = 'Size',
        Flag = 'weather_size',
        Min = 0.1,
        Max = 5,
        Default = 1,
        Increment = 0.1,
        Callback = function(New)
            Config.world.weather.size = New
        end
    })

    WeatherSection:Slider({
        Name = 'Speed',
        Flag = 'weather_speed',
        Min = 5,
        Max = 30,
        Default = 5,
        Increment = 0.1,
        Callback = function(New)
            Config.world.weather.speed = New
        end
    })

    local WeatherColorToggle = WeatherSection:Toggle({
        Name = 'Color',
        Flag = 'weather_color_enable',
        Default = false,
    })

    WeatherColorToggle:Colorpicker({
        Flag = 'weather_color',
        Default = Color3.fromRGB(255, 255, 255),
        Callback = function(State)
            Config.world.weather.color = State
        end
    })

    table.insert(Library.OnUnload, function()
        WeatherChanger:Stop()
        SkyboxChanger:restore()
    end)
end
	do -- Local
		local EffectsPage = Visuals:SubPage('Local')

		local AnimationsSection = EffectsPage:Section({ Side = 'Left', Name = 'Disable Animations', Size = 90 })
		local HitEffectsSection = EffectsPage:Section({ Side = 'Left', Name = 'Hit Effects', Size = 190 })
		local NotifySection = EffectsPage:Section({ Side = 'Right', Name = 'Hit Notify', Size = 158 })
		local TracersSection = EffectsPage:Section({ Side = 'Right', Name = 'Bullet Tracers', Size = 285 })
		local AuraSection = EffectsPage:Section({ Side = 'Right', Name = 'Aura', Size = 95 })
        local AspectRaitoSection = EffectsPage:Section({ Side = 'Left', Name = 'Aspect Ratio', Size = 95 })

		AnimationsSection:Toggle({
			Name = 'Enable',
			Flag = 'viewmodel_animations_disable',
			Default = false,
			Callback = function(State)
				Config.disable_animations.enable = State
			end
		})

		AnimationsSection:Dropdown({
			Name = 'Disabled Animations',
			Flag = 'viewmodel_animations_select',
			Items = { 'Shoot', 'Equip', 'Reload', 'Throw', 'Charge', 'Attack', 'Bobbing', 'Landing', 'Sway', 'Inspect', 'Sliding', 'Impulse', 'Aim', 'Sprint', 'Idle' },
			Multi = true,
			Callback = function(State)
				Config.disable_animations.selected = ToList(State)
			end
		})

		local HitEffectsToggle = HitEffectsSection:Toggle({
			Name = 'Hit Effects',
			Flag = 'custom_hiteffects_enable',
			Default = false,
			Callback = function(State)
				Config.custom_hiteffects.enable = State
			end
		})

		HitEffectsToggle:Colorpicker({
			Flag = 'custom_hiteffects_color',
			Default = Color3.fromRGB(255, 0, 0),
			Callback = function(State)
				Config.custom_hiteffects.color = State
			end
		})

		HitEffectsSection:Dropdown({
			Name = 'Select',
			Flag = 'custom_hiteffects_selected',
			Items = hit_effects.elements,
			Multi = true,
			Default = { 'Blood' },
			Callback = function(State)
				Config.custom_hiteffects.selected = ToList(State)
			end
		})
        HitEffectsSection:Toggle({
			Name = 'Disable ingame Damage Numbers',
			Flag = 'disable_ibgane_damage_numbers_enable',
			Default = false,
			Callback = function(State)
				Config.removal.ingame_damage_numbers = State
			end
		})
        HitEffectsSection:Toggle({
			Name = 'Disable Hurt Effect',
			Flag = 'disable_hurt_effect_enable',
			Default = false,
			Callback = function(State)
				Config.removal.remove_hurt_effect = State
			end
		})

		HitEffectsSection:Dropdown({
			Name = 'Material Override',
			Flag = 'custom_hiteffects_clone_material',
			Items = { 'Neon', 'ForceField' },
			Multi = false,
			Default = 'Neon',
			Callback = function(State)
				Config.custom_hiteffects.clone.material = State
			end
		})

		HitEffectsSection:Slider({
			Name = 'Clone Transparency',
			Flag = 'custom_hiteffects_clone_transparency',
			Min = 0,
			Max = 1,
			Default = 0.5,
			Increment = 0.01,
			Callback = function(New)
				Config.custom_hiteffects.clone.transparency = New
			end
		})

		HitEffectsSection:Slider({
			Name = 'Clone Lifetime',
			Flag = 'custom_hiteffects_clone_lifetime',
			Min = 0,
			Max = 2,
			Default = 0.8,
			Increment = 0.01,
			Suffix = 's',
			Callback = function(New)
				Config.custom_hiteffects.clone.lifetime = New
			end
		})

		NotifySection:Toggle({
			Name = 'Hit Notify',
			Flag = 'hit_notify_enable',
			Default = false,
			Callback = function(State)
				Config.hit_notify.enabled = State
			end
		})

		NotifySection:Label('命中 {target} · 伤害 {damage} · {hitpart}')

		NotifySection:Textbox({
			Flag = 'hit_notify_message',
			Placeholder = '命中 {target} | {damage} | {hitpart}',
			Default = '命中 {target} | {damage} | {hitpart}',
			Callback = function(State)
				Config.hit_notify.message = State
			end
		})

		NotifySection:Dropdown({
			Name = 'Anchor',
			Flag = 'hit_notify_anchor',
			Items = Library:ToastAnchorList(),
			Multi = false,
			Default = 'Bottom',
			Callback = function(State)
				Config.hit_notify.anchor = State

				Library:SetToastAnchor(State)
			end
		})

		NotifySection:Slider({
			Name = 'Notify Duration',
			Flag = 'hit_notify_duration',
			Min = 0.1,
			Max = 10,
			Default = 3,
			Increment = 0.1,
			Suffix = 's',
			Callback = function(New)
				Config.hit_notify.duration = New
			end
		})

		local TracersToggle = TracersSection:Toggle({
			Name = 'Bullet Tracers',
			Flag = 'bullet_tracers_enabled',
			Default = false,
			Callback = function(State)
				Config.bullet_tracers.enabled = State
			end
		})

		TracersToggle:Colorpicker({
			Flag = 'bullet_tracers_color_start',
			Default = Color3.fromRGB(255, 255, 255),
			Callback = function(State)
				Config.bullet_tracers.color_start = State
			end
		})

		TracersToggle:Colorpicker({
			Flag = 'bullet_tracers_color_end',
			Default = Color3.fromRGB(255, 255, 255),
			Callback = function(State)
				Config.bullet_tracers.color_end = State
			end
		})

		TracersSection:Dropdown({
			Name = 'Texture',
			Flag = 'bullet_tracers_texture',
			Items = { 'beam', 'lightning', 'heartrate', 'chain', 'glitch', 'swirl', 'neon' },
			Multi = false,
			Default = 'beam',
			Callback = function(State)
				Config.bullet_tracers.texture = State
			end
		})

	
		local TracerSliders = {
			{ 'Position Lerp', 'position_lerp', 0, 1, 0, 0.01, '' },
			{ 'Lifetime', 'lifetime', 0, 5, 1, 0.1, 's' },
			{ 'Width 0', 'width0', 0, 2, 0.4, 0.01, '' },
			{ 'Width 1', 'width1', 0, 2, 0.2, 0.01, '' },
			{ 'Animation Speed', 'animation_speed', 0, 10, 2, 0.1, '' },
			{ 'Glow', 'glow', 0, 7, 1, 1, '' }
		}

		for Index, Entry in next, TracerSliders do
			local Name, Field, Min, Max, Default, Increment, Suffix = Entry[1], Entry[2], Entry[3], Entry[4], Entry[5], Entry[6], Entry[7]

			TracersSection:Slider({
				Name = Name,
				Flag = 'bullet_tracers_' .. Field,
				Min = Min,
				Max = Max,
				Default = Default,
				Increment = Increment,
				Suffix = Suffix,
				Callback = function(New)
					Config.bullet_tracers[Field] = New
				end
			})
		end

		local AuraToggle = AuraSection:Toggle({
			Name = 'Aura',
			Flag = 'aura_enabled',
			Default = false,
			Callback = function(State)
				Config.aura.enabled = State

				if State then
					Aura:Enable()
				else
					Aura:Disable()
				end
			end
		})

		AuraToggle:Colorpicker({
			Flag = 'aura_color',
			Default = Color3.fromRGB(255, 255, 255),
			Callback = function(State)
				Config.aura.color = State

				Aura:UpdateColor()
			end
		})

		AuraSection:Dropdown({
			Name = 'Aura Type',
			Flag = 'aura_selected',
			Items = {
				'celestial', 'flame', 'angel', 'wind', 'starlight', 'ribbon', 'blackhole', 'twilight',
				'whirl', 'void', 'wire', 'zen', 'quake', 'sphere', 'spiral', 'tornado',
				'genesis', 'bubble', 'moon', 'mist', 'aurora',
				'hearts', 'glowing', 'heavenly', 'triangles', 'orbs'
			},
			Multi = true,
			Default = 'angel',
			Callback = function(State)
				Config.aura.selected = State

				if Config.aura.enabled then
					Aura:Apply()
				end
			end
		})
		table.insert(Library.OnUnload, function()
			Aura:Disable()
		end)
AspectRaitoSection:Toggle({
    Name = 'Enable', Flag = 'aspect_ratio_enable', Default = false,
    Callback = function(State) getgenv().eteritum.aspect_ratio.enable = State end
})
AspectRaitoSection:Slider({
    Name = 'X', Flag = 'aspect_ratio_x', Min = 0, Max = 1, Default = 1, Increment = 0.01,
    Callback = function(New)
        getgenv().eteritum.aspect_ratio.x = New
        AspectMatrix = CFrame.new(0,0,0, New,0,0, 0,getgenv().eteritum.aspect_ratio.y,0, 0,0,1)
    end
})
AspectRaitoSection:Slider({
    Name = 'Y', Flag = 'aspect_ratio_y', Min = 0, Max = 1, Default = 1, Increment = 0.01,
    Callback = function(New)
        getgenv().eteritum.aspect_ratio.y = New
        AspectMatrix = CFrame.new(0,0,0, getgenv().eteritum.aspect_ratio.x,0,0, 0,New,0, 0,0,1)
    end
})
	end
	do -- Viewmodel
		local ViewmodelPage = Visuals:SubPage('Viewmodel')

		local ChamsSection = ViewmodelPage:Section({ Side = 'Left', Name = 'Chams', Size = 214 })
		local MaterialSection = ViewmodelPage:Section({ Side = 'Left', Name = 'Material' })
		local WireframeSection = ViewmodelPage:Section({ Side = 'Right', Name = 'Wireframe', Size = 214 })
		local OffsetSection = ViewmodelPage:Section({ Side = 'Right', Name = 'Offset' })
		local OverrideWeaponStatusSection = ViewmodelPage:Section({ Side = 'Left', Name = 'Override Weapon Status', Size = 214 })




		ChamsSection:Toggle({
			Name = 'Enable',
			Flag = 'viewmodel_chams',
			Default = false,
			Callback = function(State)
				ViewmodelChams.enabled = State

				if not State then
					ViewmodelChams:reset()

					ViewmodelChams.cached_highlight = nil
				end
			end
		})

		ChamsSection:Toggle({
			Name = 'Through Walls',
			Flag = 'viewmodel_chams_through_walls',
			Default = false,
			Callback = function(State)
				ViewmodelChams.through_walls = State
				ViewmodelChams.cached_highlight = nil
			end
		})

		local FillColorToggle = ChamsSection:Toggle({
			Name = 'Fill Color',
			Flag = 'viewmodel_fill_color_toggle',
			Default = true
		})

		FillColorToggle:Colorpicker({
			Flag = 'viewmodel_chams_color2',
			Default = Color3.new(1, 1, 1),
			Callback = function(State)
				ViewmodelChams.fill_color = State
				ViewmodelChams.cached_highlight = nil
			end
		})

		local OutlineColorToggle = ChamsSection:Toggle({
			Name = 'Outline Color',
			Flag = 'viewmodel_outline_color_toggle',
			Default = true
		})

		OutlineColorToggle:Colorpicker({
			Flag = 'viewmodel_chams_color',
			Default = Color3.new(1, 1, 1),
			Callback = function(State)
				ViewmodelChams.outline_color = State
				ViewmodelChams.cached_highlight = nil
			end
		})

		ChamsSection:Slider({
			Name = 'Fill Transparency',
			Flag = 'viewmodel_chams_alpha_fill',
			Min = 0,
			Max = 10,
			Default = 0.5,
			Increment = 0.01,
			Callback = function(New)
				ViewmodelChams.fill_transparency = New
				ViewmodelChams.cached_highlight = nil
			end
		})

		ChamsSection:Slider({
			Name = 'Outline Transparency',
			Flag = 'viewmodel_chams_alpha_outline',
			Min = 0,
			Max = 1,
			Default = 0,
			Increment = 0.01,
			Callback = function(New)
				ViewmodelChams.outline_transparency = New
				ViewmodelChams.cached_highlight = nil
			end
		})

		WireframeSection:Toggle({
			Name = 'Enable',
			Flag = 'viewmodel_wireframe',
			Default = false,
			Callback = function(State)
				ViewmodelWireframe.enabled = State

				if State then
					ViewmodelWireframe:start()
				else
					ViewmodelWireframe:stop()
				end
			end
		})

		local WireframeColorToggle = WireframeSection:Toggle({
			Name = 'Custom Color',
			Flag = 'viewmodel_wireframe_custom_color',
			Default = false,
			Callback = function(State)
				ViewmodelWireframe.use_custom_color = State

				ViewmodelWireframe:updateColors()
			end
		})

		WireframeColorToggle:Colorpicker({
			Flag = 'viewmodel_wireframe_color',
			Default = Color3.new(1, 1, 1),
			Callback = function(State)
				ViewmodelWireframe.wireframe_color = State

				ViewmodelWireframe:updateColors()
			end
		})

		WireframeSection:Slider({
			Name = 'Thickness',
			Flag = 'viewmodel_wireframe_thickness',
			Min = 1,
			Max = 5,
			Default = 1,
			Increment = 0.1,
			Callback = function(New)
				ViewmodelWireframe.thickness = New

				ViewmodelWireframe:refresh()
			end
		})

		MaterialSection:Toggle({
			Name = 'Enable',
			Flag = 'viewmodel_material',
			Default = false,
			Callback = function(State)
				ViewmodelMaterial.enabled = State

				if State then
					ViewmodelMaterial:start()
				else
					ViewmodelMaterial:stop()
				end
			end
		})

		MaterialSection:Dropdown({
			Name = 'Material',
			Flag = 'viewmodel_material_selected',
			Items = { 'Neon', 'ForceField', 'Glass', 'Ice', 'Marble', 'Granite', 'Brick' },
			Multi = false,
			Default = 'Neon',
			Callback = function(State)
				ViewmodelMaterial.selected_material = State

				ViewmodelMaterial:refresh()
			end
		})

		local MaterialColorToggle = MaterialSection:Toggle({
			Name = 'Custom Color',
			Flag = 'viewmodel_material_custom_color',
			Default = false,
			Callback = function(State)
				ViewmodelMaterial.use_custom_color = State

				ViewmodelMaterial:updateColors()
			end
		})

		MaterialColorToggle:Colorpicker({
			Flag = 'viewmodel_material_color',
			Default = Color3.new(1, 1, 1),
			Callback = function(State)
				ViewmodelMaterial.material_color = State

				ViewmodelMaterial:updateColors()
			end
		})

		OffsetSection:Toggle({
			Name = 'Enable',
			Flag = 'viewmodel_offset',
			Default = false,
			Callback = function(State)
				ViewmodelOffset.enabled = State
			end
		})

		for Index, Axis in next, { 'x', 'y', 'z' } do
			OffsetSection:Slider({
				Name = string.upper(Axis),
				Flag = 'viewmodel_offset_' .. Axis,
				Min = -5,
				Max = 5,
				Default = 0,
				Increment = 0.01,
				Callback = function(New)
					ViewmodelOffset[Axis] = New
				end
			})
		end

		OverrideWeaponStatusSection:Toggle({
			Name = 'Enable',
			Flag = 'override_weapon_status_enable',
			Default = Config.override_weapon_status.enable,
			Callback = function(State)
				getgenv().eteritum.override_weapon_status.enable = State
			end
		})

		OverrideWeaponStatusSection:Dropdown({
			Name = 'Status',
			Flag = 'overr_weapon_status_select',
			Items = { 'Prime', 'Contraband' },
			Multi = false,
			Default = Config.override_weapon_status.status,
			Callback = function(State)
				getgenv().eteritum.override_weapon_status.status = State
			end
		})

		table.insert(Library.OnUnload, function()
			ViewmodelWireframe:stop()
			ViewmodelMaterial:stop()
			ViewmodelChams:reset()
		end)
	end

	local UtilityESP = {}
	do

		local Screen = Instance.new('ScreenGui');
		Screen.Name = 'UtilityESP';
		Screen.ResetOnSpawn = false;
		Screen.IgnoreGuiInset = true;
		Screen.Parent = CoreGui;

		local Cache = {}

		function UtilityESP:GetThumbnail(WeaponName)
			if WeaponName == "SubspaceTripmineHitbox" then
				local Data = ItemLibrary.ViewModels["Subspace Tripmine"]
				return Data and (Data.ImageHighResolution or Data.Image) or ""
			end

			local CosmeticData = CosmeticLibrary.Cosmetics[WeaponName]
			if CosmeticData then
				local Image = CosmeticData.ImageHighResolution or CosmeticData.Image
				if Image then
					return Image
				end

				if CosmeticData.ItemName then
					local ItemData = ItemLibrary.ViewModels[CosmeticData.ItemName] or ItemLibrary.Items[CosmeticData.ItemName]
					return ItemData and (ItemData.ImageHighResolution or ItemData.Image) or ""
				end
			end

			local ViewModelData = ItemLibrary.ViewModels[WeaponName] or ItemLibrary.Items[WeaponName]
			if ViewModelData then
				return ViewModelData.ImageHighResolution or ViewModelData.Image or ""
			end

			return ""
		end

		function UtilityESP:Add(Object, Thumbnail)
			local Font = getgenv().fonts[getgenv().eteritum.thrower_esp.font]

			local Icon = Instance.new('ImageLabel');
			Icon.BackgroundTransparency = 1;
			Icon.Size = UDim2.fromOffset(140, 140);
			Icon.Image = Thumbnail;
			Icon.Visible = false;
			Icon.Parent = Screen;

			local Name = Instance.new('TextLabel');
			Name.BackgroundTransparency = 1;
			Name.TextColor3 = Color3.new(1, 1, 1);
			Name.TextStrokeTransparency = 0;
			Name.TextStrokeColor3 = Color3.new(0, 0, 0);
			Name.TextScaled = false;
			Name.TextSize = 9;
			Name.FontFace = Font;
			Name.TextXAlignment = Enum.TextXAlignment.Center;
			Name.TextYAlignment = Enum.TextYAlignment.Center;
			Name.AnchorPoint = Vector2.new(0.5, 0.5);
			Name.Size = UDim2.fromOffset(100, 12);
			Name.Visible = false;
			Name.Parent = Screen;
			local nameGrad = Instance.new('UIGradient');
			nameGrad.Enabled = false;
			nameGrad.Parent = Name;

			local Distance = Instance.new('TextLabel');
			Distance.BackgroundTransparency = 1;
			Distance.TextColor3 = Color3.new(1, 1, 1);
			Distance.TextStrokeTransparency = 0;
			Distance.TextStrokeColor3 = Color3.new(0, 0, 0);
			Distance.TextScaled = false;
			Distance.TextSize = 9;
			Distance.FontFace = Font;
			Distance.TextXAlignment = Enum.TextXAlignment.Center;
			Distance.TextYAlignment = Enum.TextYAlignment.Center;
			Distance.AnchorPoint = Vector2.new(0.5, 0.5);
			Distance.Size = UDim2.fromOffset(100, 12);
			Distance.Visible = false;
			Distance.Parent = Screen;
			local distGrad = Instance.new('UIGradient');
			distGrad.Enabled = false;
			distGrad.Parent = Distance;

			return {
				Name = Name,
				Distance = Distance,
				Icon = Icon
			}
		end

		function UtilityESP:Remove(Object)
			if not Cache[Object] then return end

			Cache[Object].Name:Destroy()
			Cache[Object].Distance:Destroy()
			Cache[Object].Icon:Destroy()
			Cache[Object] = nil
		end

		function UtilityESP:Clear()
			for Object in next, Cache do
				self:Remove(Object)
			end
		end

		local ScanClock = 0
		local SCAN_INTERVAL = 0.2

		function UtilityESP:Rescan()
			local Flags = getgenv().eteritum.thrower_esp
			local Select = Flags.thrower_select

			if type(Select) ~= "table" then
				self:Clear()
				return
			end

			local Active = {}

			for _, Object in next, workspace:GetChildren() do
				local Selected = false
				local DisplayName = Object.Name

				for Display, Enabled in next, Select do
					if not Enabled then continue end

					local TargetName = Display == "Subspace Tripmine" and "SubspaceTripmineHitbox" or Display
					local ActualWeapon = Object.Name

					local CosmeticData = CosmeticLibrary.Cosmetics[Object.Name]
					if CosmeticData and CosmeticData.ItemName then
						ActualWeapon = CosmeticData.ItemName
					end

					if TargetName == Object.Name or TargetName == ActualWeapon then
						Selected = true
						DisplayName = Display
						break
					end
				end

				if not Selected then
					self:Remove(Object)
					continue
				end

				local Root = Object:FindFirstChildWhichIsA("BasePart")
				if not Root then continue end

				Active[Object] = true

				local Entry = Cache[Object]

				if not Entry then
					Entry = self:Add(Object, self:GetThumbnail(Object.Name))
					Cache[Object] = Entry
				end

				Entry.Root = Root
				Entry.DisplayName = DisplayName
			end

			for Object in next, Cache do
				if not Active[Object] then
					self:Remove(Object)
				end
			end
		end

		UtilityESP.Update = LPH_NO_VIRTUALIZE(function(self)
			local Flags = getgenv().eteritum.thrower_esp
			local Font = getgenv().fonts[Flags.font]

			if not Font then return end

			if not Flags.enable then
				for _, Entry in next, Cache do
					Entry.Name.Visible = false
					Entry.Distance.Visible = false
					Entry.Icon.Visible = false
				end
				return
			end

			local Now = os.clock()

			if Now - ScanClock >= SCAN_INTERVAL then
				ScanClock = Now
				self:Rescan()
			end

			local ImageEnabled = Flags.image == true
			local NameEnabled = Flags.name == true
			local DistanceEnabled = Flags.distance == true
			local CameraPosition = Camera.CFrame.Position

			for Object, Entry in next, Cache do
				local Root = Entry.Root

				if not Root or not Root.Parent then
					self:Remove(Object)
					continue
				end

				local Pos, OnScreen = Camera:WorldToViewportPoint(Root.Position)

				Entry.Icon.Visible = OnScreen and ImageEnabled
				Entry.Name.Visible = OnScreen and NameEnabled
				Entry.Distance.Visible = OnScreen and DistanceEnabled

				if not OnScreen then continue end

				if Entry.Font ~= Font then
					Entry.Font = Font
					Entry.Name.FontFace = Font
					Entry.Distance.FontFace = Font
				end

				if Entry.NameColor ~= Flags.name_color then
					Entry.NameColor = Flags.name_color
					Entry.Name.TextColor3 = Flags.name_color
				end

				if Entry.NameSize ~= Flags.name_size then
					Entry.NameSize = Flags.name_size
					Entry.Name.TextSize = Flags.name_size
				end

				if Entry.DistanceColor ~= Flags.distance_color then
					Entry.DistanceColor = Flags.distance_color
					Entry.Distance.TextColor3 = Flags.distance_color
				end

				if Entry.DistanceSize ~= Flags.distance_size then
					Entry.DistanceSize = Flags.distance_size
					Entry.Distance.TextSize = Flags.distance_size
				end

				Entry.Icon.Position = UDim2.fromOffset(Pos.X - 70, Pos.Y - 110)
				Entry.Name.Position = UDim2.fromOffset(Pos.X, Pos.Y - 7)
				Entry.Distance.Position = UDim2.fromOffset(Pos.X, Pos.Y + 7)

				if Entry.NameText ~= Entry.DisplayName then
					Entry.NameText = Entry.DisplayName
					Entry.Name.Text = Entry.DisplayName
				end

				local DistanceText = string.format("%.0fm", (CameraPosition - Root.Position).Magnitude * 0.28)

				if Entry.DistanceText ~= DistanceText then
					Entry.DistanceText = DistanceText
					Entry.Distance.Text = DistanceText
				end
			end
		end)

		Library:Connect(workspace.ChildRemoved, LPH_NO_VIRTUALIZE(function(Object)
			UtilityESP:Remove(Object)
		end))

		local NativeESP = LPH_NO_VIRTUALIZE(function()
			UtilityESP:Update()
		end)

		Library:Connect(RunService.RenderStepped, LPH_NO_VIRTUALIZE(function()
			NativeESP()
		end))

		table.insert(Library.OnUnload, function()
			UtilityESP:Clear()
			Screen:Destroy()
		end)
	end

end

do -- Misc
	do -- Character
		local CharacterPage = Misc:SubPage('Character')

		local MovementSection = CharacterPage:Section({ Side = 'Left', Name = 'Movement' })
		local ModifierSection = CharacterPage:Section({ Side = 'Right', Name = 'Modifiers' })
		local AnimationSection = CharacterPage:Section({ Side = 'Right', Name = 'Animation Player' })

		AnimationSection:Toggle({
			Name = 'Enabled',
			Flag = 'character_animation_player_enable',
			Default = false,
			Callback = function(State)
				Config.character.animation_player.enabled = State
			end
		})

		AnimationSection:Dropdown({
			Name = 'Animation',
			Flag = 'character_animation_player_animation',
			Items = Config.character.animation_player.presets_list,
			Multi = false,
			Default = 'Custom',
			Callback = function(Selected)
				Config.character.animation_player.selected = Selected
			end
		})

		AnimationSection:Textbox({
			Name = 'Custom Animation',
			Flag = 'character_animation_player_custom',
			Default = '',
			Finished = true,
			Placeholder = 'id (ex: 1234567891)',
			Callback = function(Text)
				Config.character.animation_player.custom = Text
			end
		})

		AnimationSection:Slider({
			Name = 'Speed',
			Flag = 'character_animation_player_speed',
			Min = 0,
			Max = 10,
			Default = 1,
			Increment = 1,
			Callback = function(New)
				Config.character.animation_player.speed = New
			end
		})

		AnimationSection:Slider({
			Name = 'Start',
			Flag = 'character_animation_player_start',
			Min = 0,
			Max = 100,
			Default = 0,
			Increment = 1,
			Suffix = '%',
			Callback = function(New)
				Config.character.animation_player.start_position = New
			end
		})

		AnimationSection:Slider({
			Name = 'End',
			Flag = 'character_animation_player_end',
			Min = 0,
			Max = 100,
			Default = 100,
			Increment = 1,
			Suffix = '%',
			Callback = function(New)
				Config.character.animation_player.end_position = New
			end
		})
        local AntiAimSection = CharacterPage:Section({ Side = 'Left', Name = 'Anti Aim' })
        AntiAimSection:Toggle({
    Name = 'Enabled',
    Flag = 'anti_aim_enable',
    Default = false,
    Callback = function(State)
        getgenv().eteritum.anti_aim.enable = State
    end
})

AntiAimSection:Dropdown({
    Name = 'Pitch',
    Flag = 'anti_aim_pitch_mode',
    Items = { 'down', 'custom', 'random' },
    Multi = false,
    Default = 'down',
    Callback = function(Selected)
        getgenv().eteritum.anti_aim.pitch_mode = Selected
    end
})

AntiAimSection:Slider({
    Name = 'Pitch Offset',
    Flag = 'anti_aim_pitch_offset',
    Min = -200,
    Max = 250,
    Default = 0,
    Increment = 1,
    Callback = function(New)
        getgenv().eteritum.anti_aim.pitch_offset = New
    end
})

AntiAimSection:Slider({
    Name = 'Pitch Angle',
    Flag = 'anti_aim_pitch_angle',
    Min = -250,
    Max = 180,
    Default = 0,
    Increment = 1,
    Suffix = '°',
    Callback = function(New)
        getgenv().eteritum.anti_aim.pitch_angle = New
    end
})

AntiAimSection:Dropdown({
    Name = 'Yaw',
    Flag = 'anti_aim_yaw_mode',
    Items = { 'jitter', 'spin', 'random' },
    Multi = false,
    Default = 'jitter',
    Callback = function(Selected)
        getgenv().eteritum.anti_aim.yaw_mode = Selected
    end
})

AntiAimSection:Slider({
    Name = 'Yaw Angle',
    Flag = 'anti_aim_yaw_angle',
    Min = -180,
    Max = 180,
    Default = 180,
    Increment = 1,
    Suffix = '°',
    Callback = function(New)
        getgenv().eteritum.anti_aim.yaw_angle = New
    end
})

		local Movement = {
			{ 'Fly', 'fly', 'character_fly' },
			{ 'Noclip', 'noclip', 'character_noclip' },
			{ 'Spinbot', 'spinbot', 'character_spinbot' },
			{ 'Slide Boost', 'slide_boost', 'character_slide_boost' }
		}

		local function Apply(Key, State)
			if Key == 'fly' then
				Config.character.fly.enabled = State
			elseif Key == 'noclip' then
				Config.character.noclip = State
			elseif Key == 'spinbot' then
				Config.character.spinbot.enabled = State
			elseif Key == 'slide_boost' then
				Config.character.sliding.slide_boost.enabled = State
			end
		end

		for Index, Entry in next, Movement do
			local Name, Key, Flag = Entry[1], Entry[2], Entry[3]
			local Held = false

			local Switch = MovementSection:Toggle({
				Name = Name,
				Flag = Flag .. '_enable',
				Default = false,
				Callback = function(State)
					Held = State

					Apply(Key, State)
				end
			})

			Switch:Keybind({
				Name = Name,
				Flag = Flag .. '_keybind',
				Mode = 'Toggle',
				Callback = function(State)
					Apply(Key, Held and State or false)
				end
			})

			if Key == 'fly' then
				MovementSection:Slider({
					Name = 'Fly Speed',
					Flag = 'character_fly_speed',
					Min = 10,
					Max = 300,
					Default = 100,
					Increment = 1,
					Callback = function(New)
						Config.character.fly.speed = New
					end
				})
			elseif Key == 'spinbot' then
				MovementSection:Slider({
					Name = 'Spinbot Speed',
					Flag = 'character_spinbot_speed',
					Min = 1,
					Max = 50,
					Default = 10,
					Increment = 1,
					Callback = function(New)
						Config.character.spinbot.speed = New
					end
				})
			elseif Key == 'slide_boost' then
				MovementSection:Slider({
					Name = 'Slide Boost Speed',
					Flag = 'character_slide_boost_speed',
					Min = 100,
					Max = 500,
					Default = 100,
					Increment = 1,
					Callback = function(New)
						Config.character.sliding.slide_boost.speed = New
					end
				})
			end
		end

		MovementSection:Toggle({
			Name = 'Auto Slide',
			Flag = 'character_auto_slide_enable',
			Default = false,
			Callback = function(State)
				Config.character.sliding.auto_slide = State
			end
		})

		local Modifiers = {
			-- Key 必须是 Config.character 下的真实字段名；显示名可以汉化。
			{ '人物移速', '移速', 'walkspeed_multiplier', 'character_walkspeed', 16, 100, 30 },
			{ '跳跃高度', '跳跃高度', 'jumppower_multiplier', 'character_jumppower', 20, 100, 30 }
		}

		for Index, Entry in next, Modifiers do
			local Name, Short, Key, Flag = Entry[1], Entry[2], Entry[3], Entry[4]
			local Min, Max, Default = Entry[5], Entry[6], Entry[7]

			ModifierSection:Toggle({
				Name = Name,
				Flag = Flag .. '_enable',
				Default = false,
				Callback = function(State)
					Config.character[Key].enabled = State
				end
			})

			ModifierSection:Slider({
				Name = Short,
				Flag = Flag .. '_speed',
				Min = Min,
				Max = Max,
				Default = Default,
				Increment = 1,
				Callback = function(New)
					Config.character[Key].speed = New
				end
			})
		end

		ModifierSection:Toggle({
			Name = 'Infinite Jump',
			Flag = 'character_infinite_jump_enable',
			Default = false,
			Callback = function(State)
				Config.character.infinite_jump = State
			end
		})
	end


    do
        local Autobantab = Misc:SubPage('Loadout')
        local AutoBanSection = Autobantab:Section({ Side = 'Left', Name = 'Auto Ban Weapons' })
        local AutoBanMapSection = Autobantab:Section({ Side = 'Right', Name = 'Auto Ban Map' })
        local AutoLoadoutSection = Autobantab:Section({ Side = 'Left', Name = 'Auto Loadout' })

        AutoBanSection:Toggle({
            Name = 'Enable',
            Flag = 'auto_ban_weapons_enable',
            Default = false,
            Callback = function(State)
                getgenv().eteritum.auto_ban_weapons.enable = State
            end
        })

        AutoBanSection:Dropdown({
            Name = 'First Ban',
            Flag = 'auto_ban_weapons_first_ban',
            Items = all_weapons,
            Multi = false,
            Default = '',
            Callback = function(State)
                getgenv().eteritum.auto_ban_weapons.first_ban = State
            end
        })

        AutoBanSection:Dropdown({
            Name = 'Second Ban',
            Flag = 'auto_ban_weapons_second_ban',
            Items = all_weapons,
            Multi = false,
            Default = '',
            Callback = function(State)
                getgenv().eteritum.auto_ban_weapons.second_ban = State
            end
        })

        AutoBanMapSection:Toggle({
            Name = 'Enable',
            Flag = 'auto_ban_map_enable',
            Default = false,
            Callback = function(State)
                getgenv().eteritum.auto_ban_map.enable = State
            end
        })

        AutoBanMapSection:Dropdown({
            Name = 'Ban Map',
            Flag = 'auto_ban_map_ban_map',
            Items = { 'Arena', 'Big Graveyard', 'Docks', 'Splash', 'Bridge', 'Crossroads', 'Big Crossroads', 'Shooting Range', 'Big Backrooms', 'Battleground', 'Big Arena', 'Construction', 'Playground', 'Onyx', 'Graveyard', 'Big Splash', 'Big Onyx', 'Backrooms', 'Station', 'Dimension', 'Iceberg', 'Village', 'Chess', 'Big Station', 'Westown', 'Studio', 'Museum', 'Sandbox' },
            Multi = false,
            Default = '',
            Callback = function(State)
                getgenv().eteritum.auto_ban_map.ban_map = State
            end
        })


    AutoLoadoutSection:Toggle({
        Name = 'Enable',
        Flag = 'auto_loadout_enable',
        Default = false,
        Callback = function(State)
            getgenv().eteritum.auto_loadout.enable = State
        end
    })

local AscendingClasses = { 'Primary', 'Secondary', 'Melee', 'Utility' };
local ClassDir = {
    ['primary'] = 1,
    ['secondary'] = 2,
    ['melee'] = 3,
    ['utility'] = 4,
};
for i = 1, #AscendingClasses do
    local Class = AscendingClasses[i];
    local Items = SortedItemList[Class] or {};
    local Slot = ClassDir[Class:lower()];
    AutoLoadoutSection:Dropdown({
        Name = Class,
        Flag = 'auto_loadout_class_' .. Class:lower(),
        Items = Items,
        Multi = false,
        Default = getgenv().eteritum.auto_loadout.loadout[Slot],
        Callback = function(State)
            getgenv().eteritum.auto_loadout.loadout[Slot] = State;
        end,
    });
end;
    end
	do -- Sounds
		local SoundsPage = Misc:SubPage('Sounds')

		local HitSection = SoundsPage:Section({ Side = 'Left', Name = 'Hit Sounds' })
		local ShootSection = SoundsPage:Section({ Side = 'Right', Name = 'Shoot Sounds' })

		HitSection:Toggle({
			Name = 'Enable',
			Flag = 'sounds_hitsounds_enable',
			Default = false,
			Callback = function(State)
				Config.hitsounds.enable = State

				if State then
					HitsoundsChanger:Start()
				else
					HitsoundsChanger:Stop()
				end
			end
		})

		HitSection:Button({
		Name = 'Preview Sound',
		Callback = function()
			HitsoundsChanger:PreviewSound(Config.hitsounds.selected)
		end
	})

		HitSection:Toggle({
			Name = 'Remove Default Hitsound',
			Flag = 'sounds_hitsounds_remove_default',
			Default = false,
			Callback = function(State)
				Config.hitsounds.remove_default = State
			end
		})

		local FirstHitPick = true

		HitSection:Dropdown({
			Name = 'Selected',
			Flag = 'sounds_hitsounds_sound',
			Items = HitsoundsChanger.hitsound_list,
			Multi = false,
			Default = Config.hitsounds.selected,
			Callback = function(State)
				Config.hitsounds.selected = State

				if FirstHitPick then
					FirstHitPick = false

					return
				end

			end
		})

		HitSection:Slider({
			Name = 'Volume',
			Flag = 'sounds_hitsounds_volume',
			Min = 0,
			Max = 2,
			Default = 0.5,
			Increment = 0.1,
			Callback = function(New)
				Config.hitsounds.volume = New
			end
		})

		HitSection:Slider({
			Name = 'Pitch',
			Flag = 'sounds_hitsounds_pitch',
			Min = 0.5,
			Max = 2,
			Default = 1,
			Increment = 0.1,
			Callback = function(New)
				Config.hitsounds.pitch = New
			end
		})

local ShootSounds = {}
do
    ShootSounds.sounds = {
        ['Disable'] = '',
        ['Crossbow'] = 'rbxassetid://8616930816',
        ['AK47'] = 'rbxassetid://801142899',
        ['M249'] = 'rbxassetid://2934844996',
        ['Minecraft Bow'] = 'rbxassetid://3442683707',
        ['Among Us'] = 'rbxassetid://93866204681438',
        ['Bonk'] = 'rbxassetid://5766898159',
        ['Hitmarker'] = 'rbxassetid://133749572213659',
        ['Minecraft Success Bow Hit'] = 'rbxassetid://131197435969853'
    }

    ShootSounds.originals = {}
    ShootSounds.list = {}

    for Name in next, ShootSounds.sounds do
        table.insert(ShootSounds.list, Name)
    end

    table.sort(ShootSounds.list)

    function ShootSounds:isShootAnimation(Name)
        Name = string.lower(Name)
        return string.find(Name, 'shoot') ~= nil or string.find(Name, 'quickshot') ~= nil
    end

    function ShootSounds:isSoundId(Value)
        return type(Value) == 'string' and string.find(Value, 'rbxasset') ~= nil
    end

    function ShootSounds:getShootSound(ViewModel)
        if not Config.shootsounds.enable or type(ViewModel) ~= 'table' then
            return nil
        end

        local Item = ViewModel.ClientItem
        local Fighter = Item and Item.ClientFighter

        if not Fighter or not Fighter.IsLocalPlayer then
            return nil
        end

        return self.sounds[Config.shootsounds.selected]
    end

    function ShootSounds:unload()
        for Info, Callback in next, self.originals do
            Info.SoundCallback = Callback
        end

        self.originals = {}
    end

    local OtherSounds = {}

    for Name, Info in next, AnimationLibrary.Info do
        if type(Name) == 'string' and type(Info) == 'table' and type(Info.SoundCallback) == 'function' and not ShootSounds:isShootAnimation(Name) then
            for _, Value in next, getconstants(Info.SoundCallback) do
                if ShootSounds:isSoundId(Value) then
                    OtherSounds[Value] = true
                end
            end
        end
    end

    for Name, Info in next, AnimationLibrary.Info do
        local Callback = type(Info) == 'table' and Info.SoundCallback

        if type(Name) ~= 'string' or type(Callback) ~= 'function' or not ShootSounds:isShootAnimation(Name) then
            continue
        end

        local Patches = {}
        local FirstSound = nil
        local Constants = getconstants(Callback)
        local WaitIndex = table.find(Constants, '_AnimationWait') or math.huge

        for Index, Value in next, Constants do
            if Index < WaitIndex and ShootSounds:isSoundId(Value) then
                FirstSound = FirstSound or { Callback, Index, Value }

                if not OtherSounds[Value] then
                    table.insert(Patches, { Callback, Index, Value })
                end
            end
        end

        for _, Upvalue in next, getupvalues(Callback) do
            if type(Upvalue) == 'table' and not table.isfrozen(Upvalue) then
                for Index, Value in next, Upvalue do
                    if ShootSounds:isSoundId(Value) and not OtherSounds[Value] then
                        table.insert(Patches, { Upvalue, Index, Value })
                    end
                end
            end
        end

        if #Patches == 0 and FirstSound then
            table.insert(Patches, FirstSound)
        end

        if #Patches == 0 then
            continue
        end

        ShootSounds.originals[Info] = Callback

        Info.SoundCallback = function(ViewModel, ...)
            local Id = ShootSounds:getShootSound(ViewModel)

            if not Id then
                return Callback(ViewModel, ...)
            end

            local Item = type(ViewModel) == 'table' and ViewModel.ClientItem
            local Fighter = Item and Item.ClientFighter

            if Fighter and Fighter.IsLocalPlayer then
                local Sound = Instance.new( 'Sound', game:GetService( 'SoundService' ) )
                Sound.SoundId = Id
                Sound.Volume = Config.shootsounds.volume
                Sound:Play()
            end
        end
    end

    table.insert(Library.OnUnload, function()
        ShootSounds:unload()
    end)

    ShootSection:Toggle({
        Name = 'Enable',
        Flag = 'sounds_shootsounds_enable',
        Default = false,
        Callback = function(State)
            Config.shootsounds.enable = State
        end
    })

    ShootSection:Slider({
			Name = 'Shoot Volume',
			Flag = 'shoot_voulme_yea',
			Min = 1,
			Max = 5,
			Default = 1,
			Increment = 1,
			Suffix = '%',
			Callback = function(v)
				Config.shootsounds.volume = v
			end
		})

    ShootSection:Dropdown({
        Name = 'Selected',
        Flag = 'sounds_shootsounds_selected',
        Items = ShootSounds.list,
        Multi = false,
        Default = 'Crossbow',
        Callback = function(State)
            Config.shootsounds.selected = State
        end
    })
end

	local GunModsTab = Weapons:SubPage('Gun Mods')
	do


		local FiringSection = GunModsTab:Section({ Side = 'Left', Name = 'Firing' })
		local KnifeSection = GunModsTab:Section({ Side = 'Left', Name = 'Knife' })
        local ReloadSection = GunModsTab:Section({ Side = 'Left', Name = 'Reload' })
		local CooldownSection = GunModsTab:Section({ Side = 'Right', Name = 'Cooldowns'})
        local swapweaponsection = GunModsTab:Section({ Side = 'Right', Name = 'Swap Weapon'})

		FiringSection:Toggle({
			Name = 'Recoil',
			Flag = 'recoil_enabled',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.recoil_enabled = v
			end
		})

		FiringSection:Slider({
			Name = 'Recoil Modifier',
			Flag = 'recoil_modifier',
			Min = 0,
			Max = 100,
			Default = 0,
			Increment = 1,
			Suffix = '%',
			Callback = function(v)
				getgenv().eteritum.firing.recoil_modifier = v
			end
		})
		FiringSection:Toggle({
			Name = 'Aim Modifier',
			Flag = 'aim_modifier_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.aim_enabled = v
			end
		})

		FiringSection:Slider({
			Name = 'Aim Multipler',
			Flag = 'recoil_modifier',
			Min = 0.20,
			Max = 5,
			Default = 0,
			Increment = 0.10,
			Suffix = '%',
			Callback = function(v)
				getgenv().eteritum.firing.aim_multiplier = v
			end
		})

		FiringSection:Toggle({
			Name = 'Fire Cooldown',
			Flag = 'fire_cooldown_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.fire_cooldown = v
			end
		})

		FiringSection:Slider({
			Name = 'Fire Cooldown Delay',
			Flag = 'fire_cooldown_delay',
			Min = 0,
			Max = 10,
			Default = 0,
			Increment = 0.10,
			Suffix = '%',
			Callback = function(v)
				getgenv().eteritum.firing.fire_cooldown_delay = v
			end
		})

		FiringSection:Toggle({
			Name = 'Full Auto',
			Flag = 'full_auto_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.full_auto = v
			end
		})

		FiringSection:Toggle({
			Name = 'No Spread',
			Flag = 'no_spread_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.no_spread = v
			end
		})
        FiringSection:Toggle({
			Name = 'No Impact Markers',
			Flag = 'no_impact_markers',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.no_impact_markers = v

				if v and getgenv().WXHUB_EnsureImpactHook then
					getgenv().WXHUB_EnsureImpactHook()
				end
			end
		})


		CooldownSection:Toggle({
			Name = 'Melee Cooldown',
			Flag = 'melee_cooldown_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.cooldowns.melee_enabled = v
			end
		})

		CooldownSection:Slider({
			Name = 'Melee Modifier',
			Flag = 'melee_modifier',
			Min = 0,
			Max = 100,
			Default = 0,
			Increment = 1,
			Suffix = '%',
			Callback = function(v)
				getgenv().eteritum.cooldowns.melee_modifier = v
			end
		})
		CooldownSection:Toggle({
			Name = 'Dash Cooldown',
			Flag = 'dash_cooldown_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.cooldowns.dash_enabled = v
			end
		})

		CooldownSection:Slider({
			Name = 'Dash Cooldown',
			Flag = 'dash_cooldown_modifier',
			Min = 0,
			Max = 100,
			Default = 0,
			Increment = 1,
			Suffix = '%',
			Callback = function(v)
				getgenv().eteritum.cooldowns.dash_modifier = v
			end
		})

		CooldownSection:Toggle({
			Name = 'Remove Gun Tracers',
			Flag = 'remove_gun_tracers',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.remove_gun_tracers = v

				if getgenv().WXHUB_SetGunTracers then
					getgenv().WXHUB_SetGunTracers(v)
				end
			end
		})
		FiringSection:Toggle({
			Name = 'No Muzzle Flash',
			Flag = 'no_muzzle_flash_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.firing.no_muzzle_flash = v
			end
		})
		local CustomTracersToggle = FiringSection:Toggle({
			Name = 'Custom Tracers',
			Flag = 'custom_tracers_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.custom_tracers.enable = v
			end
		})

		CustomTracersToggle:Colorpicker({
			Flag = 'custom_tracers_color',
			Default = Color3.fromRGB(255, 0, 255),
			Callback = function(v)
				getgenv().eteritum.custom_tracers.custom_color = v
			end
		})

		KnifeSection:Toggle({
			Name = 'Always Backstab',
			Flag = 'always_backstab_enable',
			Default = false,
			Callback = function(v)
			   getgenv().eteritum.knife.always_backstab = v
			end
		})

        ReloadSection:Toggle({
			Name = 'Faster Reload',
			Flag = 'faster_reload_enable',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.reload.faster_reload = v
			end
		})

        swapweaponsection:Toggle({
			Name = 'Swap Weapon',
			Flag = 'swap_weapon_enabled',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.swap_weapon.enabled = v
			end
		})
        swapweaponsection:Toggle({
			Name = 'Swap Melee When No Ammo',
			Flag = 'swap_weapon_no_ammo',
			Default = false,
			Callback = function(v)
				getgenv().eteritum.swap_weapon.swapmeleewhennoammo = v
			end
		})

	end

	
	do -- Kills
		local KillsPage = Misc:SubPage('Kills')

		local KillNotifySection = KillsPage:Section({ Side = 'Left', Name = 'Kill Notify' })
		local KillSoundSection = KillsPage:Section({ Side = 'Right', Name = 'Kill Sound' })

		KillNotifySection:Toggle({
			Name = 'Enable',
			Flag = 'kill_notify_enable',
			Default = false,
			Callback = function(State)
				Config.kill_notify.enabled = State
			end
		})

		KillNotifySection:Label('淘汰 {target}')

		KillNotifySection:Textbox({
			Flag = 'kill_notify_message',
			Placeholder = '淘汰 {target}',
			Default = '淘汰 {target}',
			Callback = function(State)
				Config.kill_notify.message = State
			end
		})

		KillNotifySection:Slider({
			Name = 'Duration',
			Flag = 'kill_notify_duration',
			Min = 0.1,
			Max = 10,
			Default = 3,
			Increment = 0.1,
			Suffix = 's',
			Callback = function(New)
				Config.kill_notify.duration = New
			end
		})

		KillSoundSection:Toggle({
			Name = 'Enable',
			Flag = 'kill_sound_enable',
			Default = false,
			Callback = function(State)
				Config.kill_sound.enabled = State
			end
		})

		KillSoundSection:Dropdown({
			Name = 'Selected',
			Flag = 'kill_sound_selected',
			Items = HitsoundsChanger.hitsound_list,
			Multi = false,
			Default = Config.kill_sound.selected,
			Callback = function(State)
				Config.kill_sound.selected = State
			end
		})

		KillSoundSection:Slider({
			Name = 'Volume',
			Flag = 'kill_sound_volume',
			Min = 0,
			Max = 2,
			Default = 0.5,
			Increment = 0.1,
			Callback = function(New)
				Config.kill_sound.volume = New
			end
		})
	end

    do
        local ExploitsPage = Misc:SubPage('Exploits')    
        local RemovalSection = ExploitsPage:Section({ Side = 'Left', Name = 'Miscellaneous' })
        local ThirdPersonSection = ExploitsPage:Section({ Side = 'Right', Name = 'Third Person' })
        local TripmineSelection = ExploitsPage:Section({ Side = 'Left', Name = 'Tripmines Trigger' })
        local GrabdropsSelection = ExploitsPage:Section({ Side = 'Right', Name = 'Grab Drops' })

        RemovalSection:Toggle({
				Name = "No Flash",
				Flag = 'remove_flashbang_effect',
				Default = false,
				Callback = function(State)
                    getgenv().eteritum.removal.remove_flash = State
				end
			})        
            
        RemovalSection:Toggle({
				Name = "No Smoke",
				Flag = 'remove_smoke_enable',
				Default = false,
				Callback = function(State)
                    getgenv().eteritum.removal.remove_smoke = State
				end
			})
         RemovalSection:Toggle({
				Name = "No Freeze",
				Flag = 'no_freeze_enable',
				Default = false,
				Callback = function(State)
                    getgenv().eteritum.removal.no_freeze = State
				end
			})
        RemovalSection:Toggle({
				Name = "No Burn Effect",
				Flag = 'no_burn_effect_enable',
				Default = false,
				Callback = function(State)
                    getgenv().eteritum.removal.remove_burn_effect = State
				end
			})        
            RemovalSection:Toggle({
				Name = "No Molotov",
				Flag = 'no_molotov_enable',
				Default = false,
				Callback = function(State)
                    getgenv().eteritum.removal.remove_molotov = State
				end
			})


        

local ThirdPersonToggle = ThirdPersonSection:Toggle({
    Name = "Enabled",
    Flag = 'third_person_enable',
    Default = false,
    Callback = function(Value)
        getgenv().eteritum.third_person.enable = Value
    end
})

ThirdPersonToggle:Keybind({
    Name = 'Third Person',
    Flag = 'third_person_keybind',
    Mode = 'Always',
    Callback = function(Value)
        getgenv().eteritum.third_person.enable = ThirdPersonToggle.Value and Value or false
    end
})

ThirdPersonSection:Toggle({
    Name = "Unlock Mouse",
    Flag = 'third_person_unlock_mouse',
    Default = false,
    Callback = function(State)
        getgenv().eteritum.third_person.unlock_mouse = State
    end
})

ThirdPersonSection:Dropdown({
    Name = "Aim Type",
    Flag = 'third_person_aim_type',
    Items = {"in", "out" },
    Multi = false,
    Default = "",
    Callback = function(State)
        getgenv().eteritum.third_person.aim_type = State
    end
})
ThirdPersonSection:Slider({
    Name = "X",
    Flag = 'third_person_x',
    Min = -10,
    Max = 10,
    Default = 3,
    Increment = 0.1,
    Callback = function(State)
        getgenv().eteritum.third_person.x = State
    end
})

ThirdPersonSection:Slider({
    Name = "Y",
    Flag = 'third_person_y',
    Min = -10,
    Max = 10,
    Default = 1.5,
    Increment = 0.1,
    Callback = function(State)
        getgenv().eteritum.third_person.y = State
    end
})

ThirdPersonSection:Slider({
    Name = "Z",
    Flag = 'third_person_z',
    Min = 0,
    Max = 20,
    Default = 7.5,
    Increment = 0.1,
    Callback = function(State)
        getgenv().eteritum.third_person.z = State
    end
})


TripmineSelection:Toggle({
    Name = "Enabled",
    Flag = 'anti_tripmine_enable',
    Default = false,
    Callback = function(State)
        getgenv().eteritum.anti_tripmine.enable = State
    end
})

TripmineSelection:Dropdown({
    Name = "Trigger",
    Flag = 'anti_tripmine_trigger',
    Items = { "our", "enemy" },
    Multi = true,
    Default = {},
    Callback = function(State)
    for k, v in State do
    end
    getgenv().eteritum.anti_tripmine.trigger = State
    end
})
TripmineSelection:Toggle({
    Name = "Target Distance",
    Flag = 'anti_tripmine_target_distance',
    Default = false,
    Callback = function(State)
        getgenv().eteritum.anti_tripmine.target_distance = State
    end
})

TripmineSelection:Slider({
    Name = "Distance",
    Flag = 'anti_tripmine_distance',
    Min = 5,
    Max = 15,
    Default = 13,
    Increment = 1,
    Callback = function(State)
        getgenv().eteritum.anti_tripmine.distance = State
    end
})


GrabdropsSelection:Toggle({
	Name = "Grab Drops",
	Flag = 'grab_drops_enable',
	Default = false,
	Callback = function(State)
        getgenv().eteritum.grab_drops.enabled = State
	end
})

GrabdropsSelection:Toggle({
	Name = "Auto Respawn",
	Flag = 'auto_respawn_enable',
	Default = false,
	Callback = function(State)
        getgenv().eteritum.auto_respawn.enabled = State
	end
})


GrabdropsSelection:Slider({
    Name = "Z",
    Flag = 'third_person_z',
    Min = 0,
    Max = 1,
    Default = 0,
    Increment = 0.01,
    Callback = function(State)
        getgenv().eteritum.auto_respawn.delay = State
    end
})



    do -- Spoofing
		local SpoofPage = Misc:SubPage('Spoofing')

		local ProfileSection = SpoofPage:Section({ Side = 'Left', Name = 'Profile' })
		local DeviceSection = SpoofPage:Section({ Side = 'Right', Name = 'Device', Size = 92 })
		local AvatarSection = SpoofPage:Section({ Side = 'Right', Name = 'Avatar' })

		local function ApplySpoofs()
			local Apply = getgenv().eteritum_apply_spoofs

			if Apply then
				pcall(Apply)
			end
		end

		local function ApplyAvatar()
			local Apply = getgenv().eteritum_apply_avatar

			if not Apply then
				return
			end

			local Target = Config.avatar_spoof.enabled and Config.avatar_spoof.user_id or LocalPlayer.UserId

			pcall(Apply, Target)
		end

		local TextSpoofs = {
			{ 'Display Name', 'display_name' },
			{ 'Username', 'username' }
		}

		for Index, Entry in next, TextSpoofs do
			local Name, Key = Entry[1], Entry[2]

			ProfileSection:Toggle({
				Name = Name,
				Flag = 'spoof_' .. Key .. '_enable',
				Default = false,
				Callback = function(State)
					Config.spoofs[Key].enabled = State

					ApplySpoofs()
				end
			})

			ProfileSection:Textbox({
				Flag = 'spoof_' .. Key .. '_value',
				Placeholder = Name,
				Callback = function(State)
					Config.spoofs[Key].value = State

					ApplySpoofs()
				end
			})
		end

		local NumberSpoofs = {
			{ 'Level', 'level', 1, 1, 500 },
			{ 'Wins', 'wins', 0, 0, 10000 },
			{ 'Winstreak', 'winstreak', 0, 0, 1000 }
		}

		for Index, Entry in next, NumberSpoofs do
			local Name, Key, Default, Min, Max = Entry[1], Entry[2], Entry[3], Entry[4], Entry[5]

			ProfileSection:Toggle({
				Name = Name,
				Flag = 'spoof_' .. Key .. '_enable',
				Default = false,
				Callback = function(State)
					Config.spoofs[Key].enabled = State

					ApplySpoofs()
				end
			})

			ProfileSection:Slider({
				Name = Name,
				Flag = 'spoof_' .. Key .. '_value',
				Min = Min,
				Max = Max,
				Default = Default,
				Increment = 1,
				Callback = function(New)
					Config.spoofs[Key].value = New

					ApplySpoofs()
				end
			})
		end

		local RankOptions = {}
		for RankName in next, RankProfile.Ranks do
			table.insert(RankOptions, RankName)
		end
		table.sort(RankOptions)
        local oldrobloxthingattribute = game:service'Players'.LocalPlayer:GetAttribute("IsRobloxEmployee")
        local oldisinfluncerattribute = game:service'Players'.LocalPlayer:GetAttribute("IsInfluencer")
        local oldplayerstatusattribute = game:service'Players'.LocalPlayer:GetAttribute("PlayerStatus")
        local SpoofHooksActive = true
        local EmployeeActive, InfluencerActive, StatusApplied = false, false, false
        local old; old = hookmetamethod(game, "__index", newcclosure(function(self, key)
            if SpoofHooksActive and self == LocalPlayer and getgenv().eteritum.verifed_badge.enable and key == "HasVerifiedBadge" then
                return true
            end
            return old(self, key)
        end))
        RunService.Heartbeat:Connect(function()
            if getgenv().eteritum.player_status.enabled then
                game:service'Players'.LocalPlayer:SetAttribute("PlayerStatus", getgenv().eteritum.player_status.selected)
                StatusApplied = true
            elseif StatusApplied then
                game:service'Players'.LocalPlayer:SetAttribute("PlayerStatus", oldplayerstatusattribute)
                StatusApplied = false
            end
        end)
        ProfileSection:Toggle({
			Name = 'Roblox Employee',
			Flag = 'roblox_employee_enable',
			Default = false,
			Callback = function(State)
                EmployeeActive = State
                if State then
                    game:service'Players'.LocalPlayer:SetAttribute("IsRobloxEmployee", true)
                else
                    game:service'Players'.LocalPlayer:SetAttribute("IsRobloxEmployee", oldrobloxthingattribute)
                end
			end
		})
        ProfileSection:Toggle({
			Name = 'Influencer',
			Flag = 'influencer_enable',
			Default = false,
			Callback = function(State)
                InfluencerActive = State
                if State then
                    game:service'Players'.LocalPlayer:SetAttribute("IsInfluencer", true)
                else
                    game:service'Players'.LocalPlayer:SetAttribute("IsInfluencer", oldisinfluncerattribute)
                end
			end
		})
        ProfileSection:Toggle({
			Name = 'Verified Badge',
			Flag = 'verified_badge_enable',
			Default = false,
			Callback = function(State)
                getgenv().eteritum.verifed_badge.enable = State
			end
		})
        ProfileSection:Toggle({
			Name = 'Nametag Spoof',
			Flag = 'nametag_spoof_enable',
			Default = false,
			Callback = function(State)
                getgenv().eteritum.player_status.enabled = State
			end
		})

		ProfileSection:Dropdown({
			Name = 'Nametag Status',
			Flag = 'nametag_status_thing',
			Items = {"Prime", "Contraband"},
			Default = false,
			Callback = function(State)
                getgenv().eteritum.player_status.selected = State
			end
		})

		ProfileSection:Toggle({
			Name = 'Rank Spoof',
			Flag = 'rank_spoof_enable',
			Default = Config.rank_spoof.enable,
			Callback = function(State)
				Config.rank_spoof.enable = State
				ApplySpoofs()
			end
		})

		ProfileSection:Dropdown({
			Name = 'Rank',
			Flag = 'rank_spoof_type',
			Items = RankOptions,
			Multi = false,
			Default = Config.rank_spoof.rank_type,
			Callback = function(State)
				Config.rank_spoof.rank_type = State
				ApplySpoofs()
			end
		})

        table.insert(Library.OnUnload, function()
            SpoofHooksActive = false
            if EmployeeActive then
                game:service'Players'.LocalPlayer:SetAttribute("IsRobloxEmployee", oldrobloxthingattribute)
            end
            if InfluencerActive then
                game:service'Players'.LocalPlayer:SetAttribute("IsInfluencer", oldisinfluncerattribute)
            end
            if StatusApplied then
                game:service'Players'.LocalPlayer:SetAttribute("PlayerStatus", oldplayerstatusattribute)
            end
        end)
		DeviceSection:Toggle({
			Name = 'Enable',
			Flag = 'device_spoof_enable',
			Default = false,
			Callback = function(State)
				Config.device_spoof.enable = State
			end
		})

		DeviceSection:Dropdown({
			Name = 'Device',
			Flag = 'device_spoof_selected',
			Items = { 'MouseKeyboard', 'Touch', 'Gamepad' },
			Multi = false,
			Default = 'MouseKeyboard',
			Callback = function(State)
				Config.device_spoof.deviceselect = State
			end
		})

		AvatarSection:Toggle({
			Name = 'Enable',
			Flag = 'avatar_spoof_enable',
			Default = false,
			Callback = function(State)
				Config.avatar_spoof.enabled = State

				ApplyAvatar()
			end
		})

		AvatarSection:Textbox({
			Flag = 'avatar_spoof_user_id',
			Placeholder = 'user id',
			Default = '1',
			Callback = function(State)
				local Id = tonumber(State)

				if not Id then
					if State ~= '' then
						Library:Notify('请输入数字用户 ID')
					end

					return
				end				Config.avatar_spoof.user_id = Id

				ApplyAvatar()
			end
		})

		local BackpackSection = SpoofPage:Section({ Side = 'Right', Name = 'Backpack Spoofing' })

		BackpackSection:Toggle({
			Name = 'Enable',
			Flag = 'backpack_spoof_enable',
			Default = false,
			Callback = function(State)
				Config.backpack_spoof.enabled = State
			end
		})

		BackpackSection:Dropdown({
			Name = 'Lootbox',
			Flag = 'backpack_spoof_lootbox',
			Items = getgenv().eteritum_backpack_lootbox_names or {},
			Multi = false,
			Default = 'Weapon Crate',
			Callback = function(State)
				Config.backpack_spoof.lootbox = State
			end
		})

		BackpackSection:Slider({

			Name = 'Amount',
			Flag = 'backpack_spoof_amount',
			Min = 1,
			Max = 999,
			Default = 999,
			Increment = 1,
			Callback = function(New)
				Config.backpack_spoof.count = New
			end
		})

		BackpackSection:Toggle({
			Name = 'Individual Mode',
			Flag = 'backpack_spoof_individual_flag',
			Default = false,
			Callback = function(State)
				Config.backpack_spoof.individual = State
			end
		})

		BackpackSection:Button({
			Name = 'Spawn Loot',
			Callback = function()
				local Apply = getgenv().eteritum_backpack_spoof

				if not Apply then
					Library:Notify('背包伪装模块未加载')

					return
				end

				local ok, err = pcall(Apply, 'force')

				if not ok then
					Library:Notify('生成失败：' .. tostring(err):sub(1, 60))
				elseif err == true then
					if Config.backpack_spoof.individual then
						Library:Notify('已生成 ' .. Config.backpack_spoof.count .. ' 个独立 ' .. Config.backpack_spoof.lootbox)
					else
						Library:Notify('已生成 ' .. Config.backpack_spoof.count .. ' 个 ' .. Config.backpack_spoof.lootbox)
					end
				else
					Library:Notify('请先启用背包伪装')
				end
			end,
			Sub = {
				Name = 'Clear Spawned',
				Callback = function()
					local Apply = getgenv().eteritum_backpack_spoof

					if Apply then
						Apply('clear')
						Library:Notify('已清除生成的战利品')
					end
				end
			}
		})

		ProfileSection:Toggle({
			Name = 'Spoof FPS',
			Flag = 'spoof_fps_enable',
			Default = false,
			Callback = function(State)
				Config.spoofs.fps.enabled = State
			end
		})

		ProfileSection:Textbox({
			Flag = 'spoof_fps_value',
			Placeholder = 'fps',
			Default = '',
			Callback = function(State)
				Config.spoofs.fps.value = tonumber(State) or ''
			end
		})

		ProfileSection:Toggle({
			Name = 'Spoof Ping',
			Flag = 'spoof_ping_enable',
			Default = false,
			Callback = function(State)
				Config.spoofs.ping.enabled = State
			end
		})

		ProfileSection:Textbox({
			Flag = 'spoof_ping_value',
			Placeholder = 'ping',
			Default = '',
			Callback = function(State)
				Config.spoofs.ping.value = tonumber(State) or ''
			end
		})

		ProfileSection:Toggle({
			Name = 'Spoof Server Region',
			Flag = 'spoof_server_region_enable',
			Default = false,
			Callback = function(State)
				Config.spoofs.server_region.enabled = State

				local Apply = getgenv().eteritum_apply_region_spoof

				if Apply then
					pcall(Apply)
				end
			end
		})

		ProfileSection:Textbox({
			Flag = 'spoof_server_region_value',
			Placeholder = 'region',
			Default = '',
			Callback = function(State)
				Config.spoofs.server_region.value = State

				local Apply = getgenv().eteritum_apply_region_spoof

				if Apply then
					pcall(Apply)
				end
			end
		})
	end
end

getgenv().WXHUB_BuildSettingsUI(Settings)
getgenv().WXHUB_BuildFeatureList()

for Index, Object in next, Window.Tabs do
	if Object.Name == 'Legitbot' then
		Object:Select()
	end
end

local Autoloaded = Library:LoadAutoload()

if Autoloaded then
	Library:Notify('已自动加载配置：' .. Autoloaded, 4)
else
	Library:Notify('WX HUB 已加载', 4)
end
end
end