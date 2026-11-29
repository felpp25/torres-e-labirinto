--!strict
-- Enchimento do ARQUIVO SOTERRADO (Lobby 1): livros, pergaminhos, velas e potes nas estantes, nas mesas e no chão.
-- NÃO faz parte do jogo: rode no datamodel Edit (MCP execute_luau), DEPOIS do scripts/lobby1-arquivo.luau; refaz só a
-- pasta "Enchimento" da área.
--
-- Origem (decisão do designer de 29/11: "misto"): peças CC0 da Poly Pizza, recoloridas para a paleta do jogo no
-- Blender (cada peça separada por papel: capa, páginas, cera, chama, barro...) e exportadas num GLB só
-- (lobby1-claude-code/modelos/arquivo/EnchimentoArquivo.glb -> asset ASSET_ID). Créditos (CC0, não exigem): Books
-- (CreativeTrio), Books (Kenney), Open Book, Scroll e Parchment (Quaternius), Candles e Candle Melted (Kay Lousberg),
-- Jar (CreativeTrio). Cache em ServerStorage.Lobby1Modelos.ArquivoEnchimento, com o pivô na base de cada peça.

local InsertService: InsertService = game:GetService("InsertService")
local ServerStorage: ServerStorage = game:GetService("ServerStorage")

local ASSET_ID = 133448412995619 -- EnchimentoArquivo
local SHELF_SCALE = 1.3 -- igual ao scripts/lobby1-arquivo.luau
local SHELF_TOPS = { 0.6, 2.8, 5.0 } -- topo das 3 prateleiras no .py (EstantePedra), antes da escala
local TABLE_TOP = 3.4 -- topo da MesaLeitura

-- centro da caixa de cada malha (EnchimentoArquivo.json, coordenadas do glTF)
local CENTERS: { [string]: Vector3 } = {
	LivrosA_Capa1 = Vector3.new(0.117, 0.657, 0),
	LivrosA_Capa2 = Vector3.new(-0.464, 0.711, 0),
	LivrosA_Capa3 = Vector3.new(-0.124, 0.663, 0),
	LivrosA_Paginas = Vector3.new(-0.003, 0.71, -0.004),
	LivrosB_Capa1 = Vector3.new(0, 0.552, 0),
	LivrosB_Capa2 = Vector3.new(-0.398, 0.536, 0.034),
	LivrosB_Capa3 = Vector3.new(0.138, 0.536, 0.034),
	LivrosB_Paginas = Vector3.new(-0.13, 0.469, 0.101),
	LivroAberto_Capa1 = Vector3.new(-0.006, 0.023, 0),
	LivroAberto_Paginas = Vector3.new(0.007, 0.131, 0.012),
	Pergaminho_Haste = Vector3.new(0, 0.129, 0),
	Pergaminho_Papel = Vector3.new(0, 0.129, 0),
	Folha_Papel = Vector3.new(0, 0.683, 0),
	Velas_Cera = Vector3.new(0, 0.504, 0),
	Velas_Chama = Vector3.new(0.042, 0.845, 0.01),
	VelaDerretida_Cera = Vector3.new(0, 0.343, 0),
	VelaDerretida_Chama = Vector3.new(0.007, 0.617, 0.005),
	Pote_Barro = Vector3.new(0, 0.55, 0),
}
-- papel -> material e cor da paleta (capas: vinho, musgo, roxo do Abismo; papel de pergaminho; chama de Áuren)
local ROLES: { [string]: { any } } = {
	Capa1 = { Enum.Material.Fabric, Color3.fromRGB(110, 40, 40) },
	Capa2 = { Enum.Material.Fabric, Color3.fromRGB(60, 95, 60) },
	Capa3 = { Enum.Material.Fabric, Color3.fromRGB(85, 50, 120) },
	Paginas = { Enum.Material.SmoothPlastic, Color3.fromRGB(214, 196, 160) },
	Papel = { Enum.Material.SmoothPlastic, Color3.fromRGB(214, 196, 160) },
	Haste = { Enum.Material.Wood, Color3.fromRGB(90, 60, 40) },
	Cera = { Enum.Material.SmoothPlastic, Color3.fromRGB(230, 220, 200) },
	Chama = { Enum.Material.Neon, Color3.fromRGB(255, 150, 60) },
	Barro = { Enum.Material.Slate, Color3.fromRGB(150, 95, 70) },
}

local function buildCache(): Folder
	assert(ASSET_ID ~= 0, "preencha ASSET_ID")
	local source = InsertService:LoadAsset(ASSET_ID)
	local root = ServerStorage:FindFirstChild("Lobby1Modelos") :: Folder
	local old = root:FindFirstChild("ArquivoEnchimento")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArquivoEnchimento"
	for _, d in source:GetDescendants() do
		if d:IsA("MeshPart") and CENTERS[d.Name] then
			local prop, role = string.match(d.Name, "^([^_]+)_(.+)$")
			assert(prop and role, d.Name)
			local model = folder:FindFirstChild(prop) or Instance.new("Model")
			model.Name = prop
			local part = d:Clone()
			part.Name = role
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = role ~= "Chama"
			local look = ROLES[role]
			part.Material = look[1]
			part.Color = look[2]
			part.CFrame = CFrame.new(CENTERS[d.Name]) * CFrame.Angles(0, math.pi, 0)
			part.Parent = model
			model.Parent = folder
		end
	end
	for _, model in folder:GetChildren() do
		local m = model :: Model
		local primary = m:FindFirstChildWhichIsA("MeshPart") :: MeshPart
		m.PrimaryPart = primary
		primary.PivotOffset = primary.CFrame:Inverse() -- pivô na base, no meio (a origem do Blender)
	end
	folder.Parent = root
	source:Destroy()
	return folder
end

local cache = buildCache()
local area = workspace.Lobby1.Roleplay["Arquivo Soterrado"]
local old = area:FindFirstChild("Enchimento")
if old then
	old:Destroy()
end
local fill = Instance.new("Folder")
fill.Name = "Enchimento"
fill.Parent = area
local rng = Random.new(2912)

local function put(name: string, cframe: CFrame, scale: number?)
	local model = (cache:FindFirstChild(name) :: Model):Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(cframe)
	model.Parent = fill
end

-- prateleiras: 1 a 3 peças por prateleira, com buracos (o arquivo é antigo); a quebrada perde a de cima
local SHELF_ITEMS = { "LivrosA", "LivrosA", "LivrosB", "LivrosB", "Pergaminho", "Pote", "VelaDerretida" }
local half = 3.0 * SHELF_SCALE -- metade do vão útil da prateleira
for _, shelf in area.Estantes:GetChildren() do
	if not shelf:IsA("Model") or shelf.Name == "EstanteTombada" then
		continue
	end
	local pivot = shelf:GetPivot()
	local broken = shelf.Name == "EstantePedraQuebrada"
	for level, top in SHELF_TOPS do
		if broken and level == 3 then
			continue
		end
		local count = rng:NextInteger(if broken then 0 else 1, 3)
		local slots = { -half * 0.62, 0, half * 0.62 }
		for i = 1, count do
			local slot = table.remove(slots, rng:NextInteger(1, #slots)) :: number
			local item = SHELF_ITEMS[rng:NextInteger(1, #SHELF_ITEMS)]
			local x = slot + rng:NextNumber(-0.5, 0.5)
			local cf = pivot * CFrame.new(x, top * SHELF_SCALE, -0.2) * CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0)
			put(item, cf)
		end
	end
end

-- mesas: livro aberto no meio, velas numa ponta, um pergaminho e às vezes uma vela derretida
for _, mesa in area.Mesas:GetChildren() do
	if mesa:IsA("Model") and string.sub(mesa.Name, 1, 5) == "Mesa_" then
		local top = mesa:GetPivot() * CFrame.new(0, TABLE_TOP, 0)
		put(
			"LivroAberto",
			top * CFrame.new(rng:NextNumber(-0.6, 0.6), 0, 0) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0)
		)
		put("Velas", top * CFrame.new(2.1, 0, rng:NextNumber(-0.6, 0.6)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0))
		put(
			"Pergaminho",
			top * CFrame.new(-2.0, 0, rng:NextNumber(-0.7, 0.7)) * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0)
		)
		if rng:NextNumber() < 0.6 then
			put("VelaDerretida", top * CFrame.new(-1.0, 0, 1.0))
		end
	end
end

-- chão: o que caiu da estante tombada e pergaminhos esquecidos aos pés da Estante dos Poceiros
local tombada = area.Estantes:FindFirstChild("EstanteTombada") :: Model?
if tombada then
	local p = tombada:GetPivot().Position
	for i = 1, 5 do
		local a = i * 1.25 + rng:NextNumber(-0.3, 0.3)
		local pos = Vector3.new(p.X + math.cos(a) * rng:NextNumber(4, 7), 0, p.Z + math.sin(a) * rng:NextNumber(4, 7))
		local item = if i % 2 == 0 then "Pergaminho" else "LivrosB"
		-- livros caídos de lado (deitados, metade da pilha ficaria embaixo do chão: sobe 0,8)
		local tilt = if item == "LivrosB"
			then CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.rad(90))
			else CFrame.identity
		put(item, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0) * tilt)
	end
end
local estante = area:FindFirstChild("EstanteDosPoceiros") :: Model
local base = estante:GetPivot()
for i, x in { -10, -7.5, 8.5 } do
	put(
		if i == 3 then "Pote" else "Pergaminho",
		base * CFrame.new(x, 0, -3.2) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
	)
end
put("Folha", base * CFrame.new(10.5, 0, -2.8) * CFrame.Angles(0, math.rad(200), math.rad(-12))) -- encostada

return `Enchimento: {#fill:GetChildren()} peças`
