## Gives Camiel real-looking fur: the fur surface of the dog model is drawn
## once as skin and then several more times, each shell a little further out,
## with fur_shell.gdshader keeping only the hairs. The white paws get a coat
## shader too, so mud and rain show there as well. Used by the playable dog
## and the menu portraits.
extends RefCounted

const FUR_SHADER := preload("res://assets/materials/fur_shell.gdshader")
const PAW_SHADER := preload("res://assets/materials/coat_paw.gdshader")
## The material names the dog model gives its fur surface and its paws.
const FUR_MATERIAL := "Berner_Fur"
const PAW_MATERIAL := "Berner_White"
const SHELLS := 12


## Adds the shells to every fur surface under root and returns every material
## whose wetness and mud camiel_coat.gd may set.
static func apply(root: Node) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	for mesh_instance: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.mesh.surface_get_material(surface)
			if source == null:
				continue
			if source.resource_name == FUR_MATERIAL:
				var skin := _fur_material(materials)
				mesh_instance.set_surface_override_material(surface, skin)
			elif source.resource_name == PAW_MATERIAL:
				var paws := ShaderMaterial.new()
				paws.shader = PAW_SHADER
				mesh_instance.set_surface_override_material(surface, paws)
				materials.append(paws)
	return materials


static func _fur_material(materials: Array[ShaderMaterial]) -> ShaderMaterial:
	var skin := ShaderMaterial.new()
	skin.shader = FUR_SHADER
	skin.set_shader_parameter("layer", 0.0)
	materials.append(skin)
	var previous: Material = skin
	for index in SHELLS:
		var shell := ShaderMaterial.new()
		shell.shader = FUR_SHADER
		shell.set_shader_parameter("layer", float(index + 1) / SHELLS)
		previous.next_pass = shell
		previous = shell
		materials.append(shell)
	return skin
