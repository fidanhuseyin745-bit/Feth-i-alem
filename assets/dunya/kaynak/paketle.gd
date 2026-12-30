extends SceneTree

## dokular.py çıktısını mipmap'li .res dokuya çevirir (.import dosyaları depoda tutulmadığı için).
## godot --headless --path . -s res://assets/dunya/kaynak/paketle.gd -- <png_klasoru>


func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for n: String in ["zemin", "yapi"]:
		var img := Image.load_from_file("%s/%s.png" % [dir, n])
		img.generate_mipmaps()
		var err: int = ResourceSaver.save(ImageTexture.create_from_image(img), "res://assets/dunya/%s.res" % n, ResourceSaver.FLAG_COMPRESS)
		print(n, " ", error_string(err))
	quit()
