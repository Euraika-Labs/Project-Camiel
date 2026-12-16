extends RefCounted
## Home activities for parents, one per adventure, plus word-specific tips.
## The dashboard (dashboard/language.py) shows the same activities; the
## Python test keeps the IDs and titles of both lists identical.

const ACTIVITIES: Array[Dictionary] = [
	{
		"id": "bal_kwijt", "title": "Waar is de bal?",
		"words": ["bal", "onder", "op", "naast", "in", "zoeken"],
		"text": "Leg een bal onder een stoel of naast de tafel. Vraag: \"Waar is de bal?\" Zoek samen en zeg wat je ziet: \"Daar! Onder de stoel.\"",
	},
	{
		"id": "honger", "title": "Samen eten",
		"words": ["appel", "banaan", "brood", "water", "eten", "drinken"],
		"text": "Benoem tijdens het eten wat er op tafel staat. Laat je kind kiezen: \"Wil je de appel of de banaan?\" Een keuze aanwijzen is al genoeg.",
	},
	{
		"id": "dieren_verstopt", "title": "Knuffels verstoppen",
		"words": ["hond", "kat", "vogel", "konijn", "beer", "pop"],
		"text": "Verstop een knuffel half achter een kussen. Vraag: \"Waar is de beer?\" Juich als hij gevonden is en zeg het woord nog eens.",
	},
	{
		"id": "regen", "title": "Nat en droog",
		"words": ["nat", "droog", "plas", "raam", "springen", "poot"],
		"text": "Kijk samen naar buiten of naar een washandje. Voel: \"Nat!\" Droog het af: \"Droog!\" Buiten mag je kind in een plas springen.",
	},
	{
		"id": "opruimen", "title": "Opruimliedje",
		"words": ["auto", "pop", "bal", "in", "op", "groot", "klein"],
		"text": "Ruim samen speelgoed op en benoem elk ding: \"De auto gaat in de bak.\" Vergelijk: \"Een grote bal, een kleine bal.\"",
	},
	{
		"id": "slapen", "title": "Slaaptijd",
		"words": ["slapen", "zitten", "deur", "neus", "oor", "oog"],
		"text": "Wijs voor het slapen samen lichaamsdelen aan: \"Waar is je neus?\" Zeg welterusten tegen de knuffels: \"Beer gaat slapen.\"",
	},
]

const GENERAL_TIPS: Array[String] = [
	"Kort en vaak werkt het best: een paar minuten per keer is genoeg.",
	"Zeg het woord zelf rustig na als je kind wijst. Nazeggen hoeft niet.",
	"Wacht even na een vraag. Peuters hebben tijd nodig om te antwoorden.",
	"Een foutje is prima. Benoem wat je kind koos en wijs dan samen het juiste aan.",
]

const STATUS_ORDER := {"supported": 0, "explored": 1, "new": 2, "recognized": 3}


static func activities() -> Array[Dictionary]:
	return ACTIVITIES


## Up to `limit` word tips, most useful first: words practised with help,
## then explored words, then new words. Recognized words are left out.
## Each tip: {word, label, status, tip}.
static func word_tips(summary: Dictionary, words: Dictionary, limit := 3) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for word: Variant in words:
		var info: Variant = words[word]
		if not (info is Dictionary):
			continue
		var stats: Dictionary = summary.get(word, {})
		var status := str(stats.get("status", "new"))
		if status == "recognized":
			continue
		var tip := str(info.get("tip", ""))
		if tip == "":
			continue
		choices.append({
			"word": str(word), "label": str(info.get("label", word)),
			"status": status, "tip": tip, "_last": int(stats.get("last", 0)),
		})
	choices.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["status"] != b["status"]:
			return STATUS_ORDER[a["status"]] < STATUS_ORDER[b["status"]]
		if a["_last"] != b["_last"]:
			return a["_last"] > b["_last"]
		return a["word"] < b["word"])
	var result: Array[Dictionary] = []
	for choice: Dictionary in choices.slice(0, limit):
		choice.erase("_last")
		result.append(choice)
	return result


## The activity that covers the most words still being learned.
static func best_activity(summary: Dictionary) -> Dictionary:
	var best: Dictionary = ACTIVITIES[0]
	var best_score := -1
	for activity: Dictionary in ACTIVITIES:
		var score := 0
		for word: String in activity["words"]:
			var status := str(summary.get(word, {}).get("status", "new"))
			score += 2 if status == "supported" else (1 if status == "explored" else 0)
		if score > best_score:
			best_score = score
			best = activity
	return best
