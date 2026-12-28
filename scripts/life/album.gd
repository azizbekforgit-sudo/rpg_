extends RefCounted
## Альбом телефона: снимки, которые прислали люди из случаев. Файлы user://album/<номер>.jpg, показывает phone_app_camera.gd.

const DIR := "user://album"
const MOST := 12 ## дальше стираем самые старые
const SIZE := Vector2i(640, 400)


## имена файлов, новые первыми
static func files() -> Array:
	var out: Array = Array(DirAccess.get_files_at(DIR)) if DirAccess.dir_exists_absolute(DIR) else []
	out = out.filter(func(f: String) -> bool: return f.ends_with(".jpg"))
	out.sort()
	out.reverse()
	return out


static func picture(file: String) -> Texture2D:
	var image := Image.load_from_file(DIR.path_join(file))
	return ImageTexture.create_from_image(image) if image else null


## снимок того, что видно сейчас, без полосок и подсказок
static func shoot(game: Game) -> void:
	var hud := game.sys("hud")
	var clean: bool = hud != null and hud.visible
	if clean:
		hud.visible_all(false)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw # этот кадр ещё с подсказкой
		await RenderingServer.frame_post_draw
		var image := game.get_viewport().get_texture().get_image()
		if image:
			keep(image)
	var state := game.sys("state")
	if clean and is_instance_valid(hud) and (state == null or state.mode() not in state.CLEAN): # меню само вернёт полоски
		hud.visible_all(true)


static func keep(image: Image) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	# середина кадра с нужными сторонами
	var want := float(SIZE.x) / SIZE.y
	var from := image.get_size()
	var cut := Vector2i(mini(from.x, int(from.y * want)), mini(from.y, int(from.x / want)))
	var out := image.get_region(Rect2i((from - cut) / 2, cut))
	out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	out.convert(Image.FORMAT_RGB8)
	out.save_jpg(DIR.path_join("%012d.jpg" % int(Time.get_unix_time_from_system())), 0.85)
	for old: String in files().slice(MOST):
		DirAccess.remove_absolute(DIR.path_join(old))
