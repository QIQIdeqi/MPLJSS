extends SceneTree

const Shell = preload("res://addons/story_editor/workbench_shell.tscn")
const OFFICIAL := "res://stories/town_quest_plan.tres"
const P00 := "res://picture_books/prologue/prologue.tres"

var failures := 0
var checks := 0
func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("STORY_WORKBENCH_SHELL: " + what)

func run() -> void:
	root.size = Vector2i(1366, 768)
	var tmp := "res://tests/.unified_picture_%d_%d.tres" % [OS.get_process_id(), Time.get_ticks_usec()]
	var original_book_hash := FileAccess.get_sha256(P00)
	var original_plan_hash := FileAccess.get_sha256(OFFICIAL)
	var shell = Shell.instantiate()
	root.add_child(shell)
	await process_frame
	var workbench = shell.task_workspace
	var book = shell.book_workspace
	expect(workbench.current_story_tab() == 0 and workbench.visible, "real official entry opens task tab")
	expect(not book.is_visible_in_tree() and workbench._tabs.visible, "there is no outside or independent book workspace")
	expect(workbench._references(2, "P00").has("主菜单 → 新游戏 / 未完序章继续"), "P00 catalog entry cannot be accidentally deleted")
	workbench.open_picture_book.emit(P00)
	expect(workbench.visible and workbench._tabs.visible and workbench.current_story_tab() == 2 and book.is_visible_in_tree(), "direct-edit action opens book body without hiding workbench chrome")
	expect(workbench.is_ancestor_of(book) and book.document_path == P00 and book.book.pages.size() == 10, "all ten opening illustrations are hosted inside the workbench")
	expect(workbench._list != null and workbench._picture_host.visible and not workbench._body.visible, "only the main container's book body is swapped")
	book.select_page(6)
	book.cue_fold.button_pressed = true
	var old: String = book.book.pages[6].subtitle_cues[0]
	var cue: TextEdit = book.find_child("CueText0", true, false)
	expect(cue != null and cue.text == old and book.cue_rows.get_child_count() == 9, "all nine follow-up captions on illustration seven are editable")
	cue.text = "改写第一条后续字幕"
	cue.text_changed.emit()
	expect(book.book.pages[6].subtitle_cues[0] == cue.text and shell.has_unsaved_changes(), "cue edit becomes dirty")
	workbench.show_story_tab(1)
	expect(workbench.visible and workbench._tabs.visible and not book.is_visible_in_tree() and shell.has_unsaved_changes(), "other tabs hide editor without disposing dirty document")
	workbench.show_story_tab(2)
	expect(book.is_visible_in_tree() and book.selected_index == 6 and book.book.pages[6].subtitle_cues[0] == "改写第一条后续字幕", "return via tab restores dirty cue editing state")
	book.undo_edit()
	expect(book.book.pages[6].subtitle_cues[0] == old, "existing undo covers subtitle cue changes")
	var undo_hold: float = book.book.pages[6].hold_seconds
	var first_time: float = book.book.pages[6].subtitle_offsets[0]
	var cue_offset: SpinBox = book.find_child("CueOffset0", true, false)
	cue_offset.value = 0.1
	expect(not book.book.validate().is_empty() and not book.cue_hint.text.is_empty(), "invalid cue interval is explained and rejected by resource validation")
	book.undo_edit()
	expect(is_equal_approx(book.book.pages[6].subtitle_offsets[0], first_time), "undo restores the cue timing")
	book.duplicate_page()
	var options: Button = book.find_child("AddSubtitleCue", true, false)
	var duplicate = book.book.pages[book.selected_index]
	expect(duplicate.subtitle_cues.size() == 9 and duplicate.subtitle_offsets == book.book.pages[6].subtitle_offsets and is_equal_approx(duplicate.hold_seconds, undo_hold), "duplicate retains all cue timings")
	var delete: Button = book.find_child("DeleteSubtitleCue8", true, false)
	delete.pressed.emit()
	expect(duplicate.subtitle_cues.size() == 8 and book.book.pages[6].subtitle_cues.size() == 9, "removing cue affects only the copied page")
	options.pressed.emit()
	expect(duplicate.subtitle_cues.size() == 9 and duplicate.subtitle_offsets[-1] > duplicate.subtitle_offsets[-2] and duplicate.subtitle_offsets[-1] < duplicate.hold_seconds, "adding cue uses a valid offset inside hold")
	shell.return_button.pressed.emit()
	expect(workbench.current_story_tab() == 0 and not book.is_visible_in_tree() and shell.has_unsaved_changes(), "back to previous tab preserves a dirty book session")
	workbench.resume_picture_book.emit()
	expect(book.is_visible_in_tree() and book.dirty, "resume re-enters pending book without reopening saved bytes")
	workbench.open_picture_book.emit("")
	expect(book.discard_dialog.visible and book.document_path == P00 and book.dirty, "switching to different book asks before dropping edits")
	book.discard_dialog.hide()
	book.discard_dialog.canceled.emit()
	expect(book.document_path == P00 and book.dirty, "cancel keeps current book and unsaved edits")
	expect(book.save_document(tmp), "save-as works inside the story tab")
	var saved_book: Resource = ResourceLoader.load(tmp, "", ResourceLoader.CACHE_MODE_IGNORE)
	expect(saved_book != null and is_equal_approx(saved_book.storybook_turn_seconds, 0.52) and saved_book.pages[6].subtitle_cues.size() == 9, "save-as preserves automatic page turns and the original captions")
	expect(workbench.plan.books.values().has(tmp) and workbench.has_unsaved_changes() and not book.dirty, "save-as registers a new book only in the current unsaved plan")
	expect(FileAccess.get_sha256(OFFICIAL) == original_plan_hash and FileAccess.get_sha256(P00) == original_book_hash, "neither original book nor official plan is rewritten")
	book.add_page()
	workbench.open_picture_book.emit("")
	book.discard_dialog.hide()
	book.discard_dialog.confirmed.emit()
	expect(book.document_path.is_empty() and book.book.pages.size() == 1 and not book.dirty, "confirming replacement opens a fresh page only after explicit discard")
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	shell.queue_free()
	await process_frame
	if failures == 0:
		print("STORY_WORKBENCH_SHELL_PASS checks=%d embedded_book P00 cue_patch undo resume confirmation save_as" % checks)
	quit(0 if failures == 0 else 1)
