class_name JournalPanel extends VBoxContainer

var content: VBoxContainer
var active := "tests"
var unlocked: Array
var tab_buttons := {}

func _init(start_tab := "tests") -> void:
	active = start_tab
	unlocked = Game.save.journal().duplicate()
	for id in Game.engine.get_snapshot()["journalUnlocked"]:
		if not unlocked.has(id):
			unlocked.append(id)
	var tabs := HFlowContainer.new()
	add_child(tabs)
	for tab in Copy.JOURNAL_TABS:
		var id: String = tab["id"]
		var b := UiBits.button(tab["label"], func():
			active = id
			render())
		tabs.add_child(b)
		tab_buttons[id] = b
	content = UiBits.column()
	add_child(content)
	render()

func render() -> void:
	UiBits.clear(content)
	var selected: Dictionary = Copy.JOURNAL_TABS[0]
	for tab in Copy.JOURNAL_TABS:
		if tab["id"] == active:
			selected = tab
		var b: Button = tab_buttons[tab["id"]]
		b.theme_type_variation = "BtnPrimary" if tab["id"] == active else "BtnGhost"
	for id in selected["entries"]:
		for entry in LawCards.CARDS:
			if entry["id"] != id:
				continue
			var p := UiBits.card(entry["title"], entry["body"] if unlocked.has(id) else "Run the related sample to unlock.")
			content.add_child(p)
			if unlocked.has(id) and entry["source"].begins_with("http"):
				p.get_child(0).add_child(UiBits.link(entry["source"]))
	if selected["id"] == "sources":
		for source in Copy.SOURCES:
			var p := UiBits.card(source["label"], "")
			p.get_child(0).add_child(UiBits.link(source["href"]))
			content.add_child(p)
		content.add_child(UiBits.card("Simulation values", "All laboratory numbers in this game are teaching values. Laboratory-validated intervals always prevail."))