--!strict
-- Círculo no chão que mostra onde um efeito de área vai cair (Chuva de Flechas no PC: segurar a tecla mostra, soltar
-- lança). Só deste cliente: fica dentro da câmera e não colide nem bloqueia raios.

local AreaPreview = {}

export type Handle = {
	move: (position: Vector3) -> (),
	hide: () -> (),
}

local function disc(name: string, diameter: number, height: number, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(height, diameter, diameter)
	return part
end

function AreaPreview.show(radius: number, color: Color3): Handle
	local folder = Instance.new("Folder")
	folder.Name = "AreaPreview"
	local fill = disc("Fill", radius * 2, 0.12, color, 0.8)
	fill.Parent = folder
	local edge = disc("Edge", radius * 2 + 0.6, 0.08, color, 0.45)
	edge.Parent = folder
	local center = disc("Center", 1.2, 0.16, color, 0.3)
	center.Parent = folder
	folder.Parent = workspace.CurrentCamera
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	local spin = 0
	return {
		move = function(position: Vector3)
			spin += 0.04
			local base = CFrame.new(position + Vector3.new(0, 0.15, 0))
			fill.CFrame = base * upright
			edge.CFrame = (base + Vector3.new(0, -0.03, 0)) * upright
			center.CFrame = base * CFrame.Angles(0, spin, 0) * upright
		end,
		hide = function()
			folder:Destroy()
		end,
	}
end

return AreaPreview
