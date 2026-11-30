extends RefCounted
## 聲音實驗室「角色說話」的試聽台詞（NE-540）；tools/voice_render.gd 也用它離線算聲音。

## 試聽台詞：[講者, 台詞, 語氣, 地方]；地方 radio 走耳機。台詞取自序章到第四章與角色說話方式（VOICE_CHARACTERS.md）。
const LINES := [
	["rin", "幹，嘴裡全是金屬味。", {"emotion": "angry", "intensity": 2, "contour": "statement"}, "dialogue"],
	["rin", "那隻機甲有多大？", {"emotion": "tense", "volume": "soft", "contour": "question"}, "dialogue"],
	["rin", "收帳人在前面搜查。", {"emotion": "tense", "volume": "soft", "pace": "fast"}, "bark"],
	["old_k", "飯要涼了喔，先吃飯吧。", {"emotion": "warm", "pace": "slow"}, "dialogue"],
	["old_k", "…又死了？", {"emotion": "sad", "volume": "soft", "pace": "slow", "contour": "question"}, "dialogue"],
	["old_k", "先站穩，機器停了。別跟一根桿子賭氣喔。", {"emotion": "afraid", "volume": "loud", "pace": "fast"}, "dialogue"],
	["egret", "小鬼，你遲到三分鐘了。", {"emotion": "tease", "intensity": 2}, "bubble"],
	["egret", "還要我再講一次啊？", {"emotion": "tease", "intensity": 2, "pace": "fast", "contour": "rhetorical"}, "dialogue"],
	["egret", "今晚要去看一個人，差事明天再說。", {"emotion": "neutral", "volume": "soft"}, "dialogue"],
	["lamp", "耳機聽得到嗎？我是燈，今晚幫你看路。", {"emotion": "warm", "intensity": 2, "pace": "fast"}, "radio"],
	["lamp", "前面穿黃衣服的是收帳人，下手比保全重。", {"emotion": "tense"}, "radio"],
	["lamp", "以前的聲音……不一定跟現在一樣啦。", {"emotion": "sad", "intensity": 2, "volume": "soft"}, "radio"],
	["ali", "想擦乾就進來，桌邊有乾布。", {"emotion": "warm"}, "bubble"],
	["ali", "你想先回家，還是留下吃一碗？", {"emotion": "warm", "contour": "question"}, "dialogue"],
	["ali", "本金我認，可是付過的又被算進去。", {"emotion": "cold"}, "dialogue"],
	["linden", "今天有吃飯嗎？", {"emotion": "warm", "pace": "slow", "contour": "question"}, "dialogue"],
	["linden", "我今天不想聽太多。妳先念她寫了要找哪些人。", {"emotion": "tired", "volume": "soft"}, "dialogue"],
	["su", "今天港區降雨，水位比昨天高四公分。", {"emotion": "neutral"}, "radio"],
	["su", "有些人只同意列復原費，沒有同意公開名字。那行我會留空。", {"emotion": "cold", "volume": "soft"}, "dialogue"],
	["ye", "我是天穹的葉，負責這次帳務抽查。", {"emotion": "cold"}, "dialogue"],
	["ye", "從數字上看，這期多加的二十不成立。", {"emotion": "neutral"}, "dialogue"],
	["yong", "我數到三。", {"emotion": "angry", "intensity": 3, "volume": "loud"}, "dialogue"],
	["yong", "小薇，傘放在腳邊就好，不要離開椅子。", {"emotion": "warm", "volume": "soft"}, "dialogue"],
	["voice", "歡迎使用天穹備份服務。", {"emotion": "warm", "volume": "soft"}, "dialogue"],
	["voice", "再來一次，沒關係。", {"emotion": "warm", "volume": "soft", "pace": "slow"}, "dialogue"],
]
