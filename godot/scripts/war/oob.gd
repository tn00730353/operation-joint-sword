class_name OOB
## Order of battle, waves, story and news. All people and channels are fictional.

static func _s(o: Dictionary) -> Dictionary:
	var d := {"hits": 1, "acc": 0.85, "cd": 0, "vs": {"sea": 1.0, "air": 1.0, "ballistic": 0.2}, "effect": "", "profile": "arc", "look": "missile"}
	d.merge(o, true)
	return d

static func _a(o: Dictionary) -> Dictionary:
	var d := {"hits": 1, "acc": 0.84, "w": 1, "all": false, "city": false, "profile": "arc", "look": "yj"}
	d.merge(o, true)
	return d

static var BRANCHES := {
	"army": {
		"name": "陸軍・海鋒大隊", "en": "ROC ARMY · COASTAL DEFENSE", "strike": "岸置雄風飛彈先制打擊",
		"desc": "海鋒大隊雄風飛彈車、天弓三型防空連與雷霆2000多管火箭沿港區分散部署。耐打，反艦火力強。",
		"ready": "海鋒大隊已進入陣地，天弓三型雷達開機，雷霆2000待命。",
		"units": [
			{"name": "雄風二型機動飛彈車", "model": "hf", "hp": 150, "skills": [
				_s({"name": "雄風二型 反艦飛彈", "kind": "missile", "look": "hf2", "profile": "skim", "dmg": [52, 70], "acc": 0.86, "vs": {"sea": 1.0, "air": 0.2, "ballistic": 0.0}, "desc": "次音速掠海，對艦重創"}),
				_s({"name": "雄風三型 超音速齊射", "kind": "missile", "look": "hf3", "profile": "sprint", "hits": 2, "dmg": [32, 42], "acc": 0.84, "cd": 2, "vs": {"sea": 1.0, "air": 0.2, "ballistic": 0.0}, "desc": "兩枚超音速，冷卻 2 回合"})]},
			{"name": "天弓三型防空連", "model": "tk3", "hp": 125, "skills": [
				_s({"name": "天弓三型 攔截", "kind": "interceptor", "look": "tk", "profile": "vls", "dmg": [55, 72], "acc": 0.9, "vs": {"sea": 0.3, "air": 1.0, "ballistic": 1.0}, "desc": "垂直發射，對空與反彈道"}),
				_s({"name": "區域防空傘", "kind": "buff", "cd": 3, "effect": "shield", "desc": "下次敵方攻擊傷害減 45%，冷卻 3"})]},
			{"name": "雷霆2000 多管火箭", "model": "rt2000", "hp": 165, "skills": [
				_s({"name": "雷霆2000 覆蓋射擊", "kind": "rocket", "look": "rocket", "profile": "arc", "hits": 6, "dmg": [7, 11], "acc": 0.76, "vs": {"sea": 1.0, "air": 0.1, "ballistic": 0.0}, "effect": "suppress", "desc": "火箭彈覆蓋，敵方攻擊減 20% 兩回合"}),
				_s({"name": "Mk45 長程火箭", "kind": "rocket", "look": "rocket", "profile": "ballistic", "hits": 3, "dmg": [15, 20], "acc": 0.8, "cd": 2, "vs": {"sea": 1.0, "air": 0.1, "ballistic": 0.0}, "desc": "長程高拋，冷卻 2"})]},
		],
		"reactions": [
			{"name": "天弓三型攔截", "desc": "七成機會完全攔下", "chance": 0.7, "full": true, "fail": 0.0, "charges": 4, "fx": "sam"},
			{"name": "機動轉移陣地", "desc": "五成五完全躲開，失敗仍減傷 30%", "chance": 0.55, "full": true, "fail": 0.3, "charges": 3, "fx": "move"},
			{"name": "偽裝煙幕", "desc": "一定減傷 50%", "chance": 1.0, "full": false, "reduce": 0.5, "charges": 3, "fx": "smoke"},
		]
	},
	"navy": {
		"name": "海軍・特遣艦隊", "en": "ROC NAVY · TASK GROUP", "strike": "艦隊雄風飛彈先制打擊",
		"desc": "康定級巡防艦、沱江級巡邏艦與 S-70C 海鷹反潛直升機組成特遣隊。攻守平均，MK-46 魚雷能重創敵艦。",
		"ready": "康定級艦隊已就位，沱江級艦前出，海鷹直升機升空。",
		"units": [
			{"name": "康定級巡防艦", "model": "kangding", "hp": 175, "skills": [
				_s({"name": "雄風二型 反艦飛彈", "kind": "missile", "look": "hf2", "profile": "skim", "dmg": [54, 72], "acc": 0.86, "vs": {"sea": 1.0, "air": 0.2, "ballistic": 0.0}, "desc": "掠海飛行，對艦重創"}),
				_s({"name": "海劍二 防空飛彈", "kind": "interceptor", "look": "tk", "profile": "vls", "dmg": [50, 66], "acc": 0.88, "cd": 1, "vs": {"sea": 0.3, "air": 1.0, "ballistic": 0.5}, "desc": "垂直發射，對空，冷卻 1"})]},
			{"name": "沱江級巡邏艦", "model": "tuojiang", "hp": 110, "skills": [
				_s({"name": "雄風三型 超音速飛彈", "kind": "missile", "look": "hf3", "profile": "sprint", "hits": 2, "dmg": [30, 40], "acc": 0.84, "vs": {"sea": 1.0, "air": 0.2, "ballistic": 0.0}, "desc": "兩枚，末段超音速衝刺"}),
				_s({"name": "煙幕掩護", "kind": "buff", "cd": 3, "effect": "evade", "desc": "全隊閃避提升兩回合，冷卻 3"})]},
			{"name": "S-70C 海鷹反潛直升機", "model": "s70", "hp": 90, "skills": [
				_s({"name": "MK-46 魚雷", "kind": "torpedo", "look": "torpedo", "profile": "water", "dmg": [62, 84], "acc": 0.76, "cd": 2, "vs": {"sea": 1.0, "air": 0.0, "ballistic": 0.0}, "desc": "只能打艦艇，冷卻 2"}),
				_s({"name": "吊放聲納標定", "kind": "ew", "effect": "mark", "desc": "敵方受到傷害加 25%，三回合"})]},
		],
		"reactions": [
			{"name": "方陣快砲攔截", "desc": "六成五完全攔下", "chance": 0.65, "full": true, "fail": 0.0, "charges": 4, "fx": "ciws"},
			{"name": "干擾絲誘餌", "desc": "六成完全誘偏，失敗仍減傷 25%", "chance": 0.6, "full": true, "fail": 0.25, "charges": 3, "fx": "chaff"},
			{"name": "全速規避", "desc": "一定減傷 40%", "chance": 1.0, "full": false, "reduce": 0.4, "charges": 4, "fx": "move"},
		]
	},
	"air": {
		"name": "空軍・聯隊", "en": "ROCAF · INTERCEPT", "strike": "空中先制打擊",
		"desc": "F-16V、IDF 經國號與幻象2000-5 升空迎敵。對空最強，動作靈活，機體比較脆弱。",
		"ready": "F-16V 雙機已升空，經國號與幻象2000 跟進，雷達鎖定中。",
		"units": [
			{"name": "F-16V 戰隼", "model": "f16v", "hp": 125, "skills": [
				_s({"name": "AIM-120 中程飛彈", "kind": "missile", "look": "aim120", "profile": "arc", "dmg": [56, 74], "acc": 0.88, "vs": {"sea": 0.2, "air": 1.0, "ballistic": 0.0}, "desc": "超視距，對空重創"}),
				_s({"name": "AGM-84 魚叉飛彈", "kind": "missile", "look": "harpoon", "profile": "skim", "dmg": [52, 70], "acc": 0.84, "cd": 1, "vs": {"sea": 1.0, "air": 0.2, "ballistic": 0.0}, "desc": "掠海，對艦重創，冷卻 1"})]},
			{"name": "IDF 經國號", "model": "idf", "hp": 100, "skills": [
				_s({"name": "ALQ-184 電子干擾", "kind": "ew", "effect": "jam", "desc": "敵方命中減 30%，三回合"}),
				_s({"name": "萬劍彈 防區外打擊", "kind": "missile", "look": "harpoon", "profile": "skim", "dmg": [40, 54], "acc": 0.86, "cd": 2, "vs": {"sea": 1.0, "air": 0.4, "ballistic": 0.0}, "effect": "mark", "desc": "命中後敵方受傷加 25%，冷卻 2"})]},
			{"name": "幻象2000-5", "model": "m2000", "hp": 115, "skills": [
				_s({"name": "MICA 近距飛彈", "kind": "missile", "look": "aim120", "profile": "arc", "hits": 2, "dmg": [24, 32], "acc": 0.8, "vs": {"sea": 0.2, "air": 1.0, "ballistic": 0.0}, "desc": "兩枚，高機動"}),
				_s({"name": "掩護攔截", "kind": "buff", "cd": 2, "effect": "cover", "desc": "下次應對成功率加 25%，冷卻 2"})]},
		],
		"reactions": [
			{"name": "熱焰彈", "desc": "七成完全誘偏", "chance": 0.7, "full": true, "fail": 0.0, "charges": 4, "fx": "flare"},
			{"name": "高 G 迴避", "desc": "五成完全躲開，失敗仍減傷 30%", "chance": 0.5, "full": true, "fail": 0.3, "charges": 4, "fx": "move"},
			{"name": "ALQ-184 反制", "desc": "一定減傷 50%", "chance": 1.0, "full": false, "reduce": 0.5, "charges": 3, "fx": "chaff"},
		]
	},
}

static var ENEMY := {
	"t054a": {"name": "共軍 054A 型護衛艦", "en": "PLAN TYPE 054A FRIGATE", "domain": "sea", "model": "t054a", "hp": 210, "eta": 68, "attacks": [
		_a({"name": "鷹擊-83 反艦飛彈", "kind": "missile", "profile": "skim", "dmg": [28, 38], "w": 3}), _a({"name": "76 毫米艦砲", "kind": "shell", "hits": 4, "dmg": [6, 9], "acc": 0.74, "w": 2}), _a({"name": "電子干擾", "kind": "ew", "w": 1})]},
	"wl2": {"name": "共軍 翼龍-2 無人機群", "en": "PLA WING LOONG II UAV", "domain": "air", "model": "wl2", "n": 4, "hp": 125, "eta": 52, "attacks": [
		_a({"name": "藍箭-7 飛彈", "kind": "missile", "profile": "dive", "hits": 3, "dmg": [9, 13], "acc": 0.8, "w": 3}), _a({"name": "光電偵照標定", "kind": "spot", "w": 1})]},
	"t052d": {"name": "共軍 052D 型驅逐艦", "en": "PLAN TYPE 052D DESTROYER", "domain": "sea", "model": "t052d", "hp": 290, "eta": 78, "attacks": [
		_a({"name": "鷹擊-18 超音速飛彈齊射", "kind": "missile", "profile": "sprint", "hits": 3, "dmg": [14, 19], "acc": 0.82, "w": 3}), _a({"name": "130 毫米主砲", "kind": "shell", "hits": 5, "dmg": [6, 9], "acc": 0.72, "w": 2}), _a({"name": "電子壓制", "kind": "ew", "w": 1})]},
	"j16": {"name": "共軍 殲-16 編隊", "en": "PLAAF J-16 FLIGHT", "domain": "air", "model": "j16", "n": 4, "hp": 170, "eta": 44, "attacks": [
		_a({"name": "KD-88 空對地飛彈", "kind": "missile", "profile": "arc", "hits": 2, "dmg": [15, 21], "w": 3}), _a({"name": "鷹擊-91 反輻射飛彈", "kind": "missile", "profile": "sprint", "dmg": [24, 32], "acc": 0.8, "w": 2})]},
	"j20": {"name": "共軍 殲-20 匿蹤戰機", "en": "PLAAF J-20 STEALTH", "domain": "air", "model": "j20", "n": 2, "hp": 190, "eta": 40, "attacks": [
		_a({"name": "霹靂-15 遠程飛彈", "kind": "missile", "profile": "arc", "hits": 2, "dmg": [18, 24], "acc": 0.86, "w": 3}), _a({"name": "匿蹤突穿干擾", "kind": "ew", "w": 1})]},
	"t055": {"name": "共軍 055 型驅逐艦", "en": "PLAN TYPE 055 DESTROYER", "domain": "sea", "model": "t055", "hp": 380, "eta": 84, "attacks": [
		_a({"name": "鷹擊-21 高超音速飛彈", "kind": "ballistic", "profile": "ballistic", "hits": 2, "dmg": [22, 30], "acc": 0.84, "w": 3}), _a({"name": "鷹擊-18 齊射", "kind": "missile", "profile": "sprint", "hits": 3, "dmg": [12, 17], "acc": 0.82, "w": 2}), _a({"name": "130 毫米主砲", "kind": "shell", "hits": 5, "dmg": [6, 9], "acc": 0.72, "w": 1})]},
	"t075": {"name": "共軍 075 型兩棲攻擊艦", "en": "PLAN TYPE 075 LHD", "domain": "sea", "model": "t075", "hp": 360, "eta": 92, "attacks": [
		_a({"name": "兩棲突擊車搶灘", "kind": "missile", "profile": "arc", "dmg": [38, 50], "acc": 0.8, "w": 2}), _a({"name": "直-10 攻擊直升機火箭", "kind": "rocket", "profile": "arc", "dmg": [10, 15], "acc": 0.85, "all": true, "w": 2}), _a({"name": "艦砲壓制", "kind": "shell", "hits": 5, "dmg": [6, 9], "acc": 0.72, "w": 1})]},
	"df15": {"name": "火箭軍 東風-15 彈道飛彈", "en": "PLARF DF-15 SRBM SALVO", "domain": "air", "model": "rv", "n": 6, "hp": 150, "eta": 34, "ballistic": true, "attacks": [
		_a({"name": "東風-15 聯合火力打擊", "kind": "ballistic", "profile": "ballistic", "hits": 3, "dmg": [16, 24], "acc": 0.86, "city": true, "w": 3}), _a({"name": "東風-11 飽和打擊", "kind": "ballistic", "profile": "ballistic", "hits": 4, "dmg": [8, 12], "acc": 0.8, "all": true, "w": 2})]},
}

const WAVE_POOL := [["t054a", "wl2"], ["t052d", "j16"], ["t075", "t052d"], ["t055", "j20"], ["t054a", "j16", "wl2"], ["t075", "t055"], ["t052d", "j20", "wl2"]]
const WAVES_PER_DAY := 3

static func is_taipei_wave(i: int) -> bool:
	return i % 4 == 3

static func wave_def(i: int) -> Array:
	if is_taipei_wave(i):
		return ["df15", "t055" if i > 6 else "t052d", "j20"]
	if i < 3:
		return WAVE_POOL[i]
	return WAVE_POOL[3 + ((i - 3) % (WAVE_POOL.size() - 3))]

static func wave_scale(i: int) -> Vector2:
	var k := maxf(0.0, i - 2.0)
	return Vector2(1.0 + 0.12 * k, 1.0 + 0.06 * k)

const NUM := ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
static func zh(n: int) -> String:
	if n <= 10:
		return NUM[n - 1]
	if n < 20:
		return "十" + NUM[n - 11]
	if n < 100:
		return NUM[n / 10 - 1] + "十" + (NUM[n % 10 - 1] if n % 10 else "")
	return str(n)

static func wave_name(i: int) -> String:
	return "第%s波" % zh(i + 1)

const STRATS := [
	{"id": "track", "name": "持續追蹤監控", "desc": "接敵延後 20 秒，交戰時我方命中加 10%"},
	{"id": "jam", "name": "電子干擾", "desc": "接敵延後 12 秒，前三回合敵方命中減 25%"},
	{"id": "evac", "name": "疏散周邊民眾", "desc": "引導港區民眾進避難所，疏散率加 20%"},
	{"id": "strike", "name": "先制打擊", "desc": "立刻接敵，我方先攻，首回合傷害加 30%"},
	{"id": "flank", "name": "誘敵包夾", "desc": "立刻接敵，敵方全程受傷加 35%，但敵方先動"},
]

const CMD := "作戰中心指揮官・林岳澄 上校"
const RADAR := "雷達官・許芷晴 上士"
const CIV := "民防志工・蔡美玲"
const FRONT := {"army": "海鋒大隊連長・吳承翰 少校", "navy": "康定級艦長・鄭立衡 中校", "air": "F-16V 長機「獵隼」・陳以安 少校"}

## Each night: [speaker, text]. Speaker "" is the front-line officer of the chosen branch.
static var STORY := [
	[[CMD, "第一天撐過去了。各單位輪流休息，維修班連夜搶修。"],
		[RADAR, "雷達顯示對岸港口還有大量船團在集結，明天只會更多。"],
		["", {"army": "雄風車已經換好陣地，偽裝網也鋪上了，弟兄們說守得住。", "navy": "康定艦補完彈藥，海劍二全滿，我們明早再出港。", "air": "獵隼呼叫作戰中心，雙機落地加油掛彈，天亮前回到空中。"}],
		[CIV, "避難所裡的長輩都安頓好了，小朋友剛睡著。你們也要保重。"]],
	[[RADAR, "今天攔下的東風飛彈殘骸落在出海口，沒有傷到人。"],
		[CMD, "情資顯示火箭軍還在調動，台北那邊要我們分擔攔截。"],
		["", {"army": "天弓三型的發射筒補好了，明天先打彈道飛彈。", "navy": "沱江艦的弟兄說，下次要再貼近一點打。", "air": "經國號的干擾莢艙修好了，明天我們先進去壓制。"}],
		[CIV, "港邊的便當店老闆送了兩百個便當到陣地，說是請國軍吃的。"]],
	[[CMD, "第三天了。補給線還通，電力公司正在搶修停電的區域。"],
		[RADAR, "我媽傳訊息問我什麼時候回家。我說，等天晴。"],
		["", {"army": "有兩台車今天被打中，人都救出來了，車明天換新的。", "navy": "方陣快砲打到砲管發燙，維修長說已經換好了。", "air": "今天有一架僚機彈射，人在海上被救起來了，平安。"}],
		[CIV, "捐血站排了好長的隊，大家都想幫忙。"]],
	[[RADAR, "海象轉差，明天可能起霧，雷達會比較辛苦。"],
		[CMD, "霧裡更要沉住氣。看清楚再打，每一發都很珍貴。"],
		["", {"army": "備用陣地都測好了，霧再大也找得到位置。", "navy": "霧天正好掩護我們，明天換我們先發現他們。", "air": "霧天低空危險，但我們會在雲上等他們。"}],
		[CIV, "巷口的雜貨店還開著，老闆說只要燈還亮，大家就知道這裡還有人。"]],
	[[CMD, "每一天都有人撐著。明天，我們繼續。"],
		[RADAR, "雷達正常，通信正常，所有單位回報完畢。"],
		["", {"army": "海鋒大隊全員就位。", "navy": "艦隊全員就位。", "air": "獵隼編隊全員就位。"}],
		[CIV, "城市的燈還亮著。謝謝你們。"]],
]

## Fictional channels. ISLE24 is local; MERIDIAN, JNX and CWS WORLD are foreign desks.
const CHANNELS := {
	"ISLE24": Color(0.82, 0.12, 0.1), "MERIDIAN": Color(0.12, 0.3, 0.62), "JNX": Color(0.85, 0.85, 0.86), "CWS WORLD": Color(0.9, 0.52, 0.08)}

const NEWS_OPEN := [
	["ISLE24", "插播快訊", "共軍機艦大規模越過海峽中線，國軍全面進入備戰。"],
	["MERIDIAN", "BREAKING", "台灣海峽航運全面暫停，晶片類股重挫。"],
	["JNX", "緊急速報", "南西諸島發布警戒，日本政府召開國安會議。"],
	["ISLE24", "最新", "國防部：高雄外海偵獲共軍艦艇編隊，請民眾留意國家級警報。"],
]

static func wave_news(i: int, defs: Array) -> Array:
	var names: Array = []
	for k in defs:
		names.append(ENEMY[k]["name"].replace("共軍 ", "").replace("火箭軍 ", ""))
	var n := "、".join(names)
	if is_taipei_wave(i):
		return [
			["ISLE24", "殲滅台北計畫", "國安單位證實，共軍啟動代號「殲滅台北」的聯合火力打擊，彈道飛彈正朝北部飛來。"],
			["CWS WORLD", "LIVE", "台北上空出現多道攔截飛彈尾跡，市區防空警報持續。"],
		]
	var pool := [
		["ISLE24", "戰況", "國防部：%s正接近高雄外海，%s已就位迎戰。" % [n, "國軍"]],
		["MERIDIAN", "LIVE", "衛星影像顯示，%s正向台灣西南方移動。" % n],
		["JNX", "速報", "防衛省：在台灣周邊確認%s活動。" % n],
		["ISLE24", "生活", "高雄市府：捷運與輕軌暫停地面路段，地下車站開放民眾避難。"],
		["CWS WORLD", "ANALYSIS", "專家指出，共軍正測試台灣南部防線的反應速度。"],
	]
	return [pool[0], pool[1 + (i % 4)]]

static func day_news(day: int, kills: int, tpe: float, khh: float) -> Array:
	return [
		["ISLE24", "開戰第%s天" % zh(day), "國軍至今擊毀 %d 個目標。台北受損 %d%%，高雄受損 %d%%，水電大致正常。" % [kills, int(tpe), int(khh)]],
		["MERIDIAN", "DAY %d" % day, "台灣防線第%s天仍在運作，國際社會呼籲停火。" % zh(day)],
	]
