# 零件、義肢攤與電話亭的文字

零件、身上的改裝、修義肢的藤叔和電話亭要用的字，中文、日文、英文。做到哪一樣就從這裡照抄，不另外寫。設計見 [零件、流派與配置](DESIGN.md)，資料格式見 [零件的資料格式](DATA.md)。

- 說明只寫功能，一句好處、一句代價，寫法與用詞見 [說明文字規範](../20-campaign-experience/INSTRUCTION_TEXT.md) 的「裝備與設定的說明」。功能還沒做的，數字以做出來的為準，改了要回來改這裡。
- ★ 是全遊戲只有一個的孤品。
- 名字和台詞使用者還沒有看完，看過之前，已經在遊戲裡的「龍息口」和六個臂盾零件先不改名。
- 日文、英文還沒有請母語的人看過。
- id 是建議，做的時候以資料檔為準。

## 1. 武器零件

### 霰彈槍（`spread`）

| id | 設計的名字 | 名字 | 日文 | 英文 |
| --- | --- | --- | --- | --- |
| `spread_dragon` | 龍息口 | 噴火嘴 | 炎のマズル | Fire Muzzle |
| `spread_choke` | 收束口 | 細嘴 | 細口マズル | Narrow Muzzle |
| `spread_fork` | 電叉口 | 電叉 | 電極マズル | Shock Fork |
| `spread_slug` | 重彈機 | 轟門機 | ドア破りの機関部 | Door Breaker |
| `spread_dump` | 連放機 | 清倉 | 撃ち切り機関部 | Empty the Tube |
| `spread_long_tube` | 長彈倉 | 長管 | ロングチューブ | Long Tube |
| `spread_recoil` | 反衝托 | 吊車簧★ | クレーンのばね★ | Crane Spring★ |
| `spread_sawn` | 鋸掉的托 | 半截托 | 短い銃床 | Sawn Stock |

| 名字 | 好處 | 代價 |
| --- | --- | --- |
| 噴火嘴 | 命中的敵人會燃燒 3 秒。<br>当たった敵が3秒燃える。<br>Enemies you hit burn for 3 seconds. | 只有近距離會點燃敵人。下雨時燃燒縮短為 1 秒。<br>近距離の敵にだけ火がつく。雨の中では1秒で消える。<br>Only ignites enemies at close range. In the rain, they burn for just 1 second. |
| 細嘴 | 鐵砂更集中，中距離也能造成傷害。<br>散弾がまとまり、中距離でも効く。<br>Pellets stay together and still hurt at mid range. | 近距離一次只能命中一個敵人。<br>近くでは一度に一人にしか当たらない。<br>Up close, it only hits one enemy at a time. |
| 電叉 | 命中的機械敵人會短暫硬直。<br>当たった機械が一瞬止まる。<br>Machines you hit stop for a moment. | 對人的傷害較低。<br>人へのダメージは低い。<br>Does less damage to people. |
| 轟門機 | 長按後放開：擊飛敵人。<br>長押しして放すと、相手を吹き飛ばす。<br>Hold and release to blast someone back. | 每次消耗 2 發子彈。<br>一度に2発使う。<br>Uses two shells. |
| 清倉 | 長按後放開：射出剩下的所有子彈。<br>長押しして放すと、残りの弾を全部撃つ。<br>Hold and release to fire every shell left. | 之後要從第 1 發開始裝填。<br>そのあと、1発目から込め直す。<br>You then reload from the first shell. |
| 長管 | 可以裝 8 發子彈。<br>8発入る。<br>Holds eight shells. | 裝滿需要的時間較長。<br>満タンにするまで時間がかかる。<br>Takes longer to fill. |
| 吊車簧 | 在空中開槍，會往反方向移動。<br>空中で撃つと、撃った方向と反対へ飛ぶ。<br>Firing in the air pushes you the opposite way. | 在地面開槍會後退半步。<br>地上で撃つと、半歩下がる。<br>Firing on the ground pushes you back half a step. |
| 半截托 | 更換到這把槍的速度更快。第 2 級：衝刺不會中斷換彈。<br>この銃への持ち替えが速い。レベル2：ダッシュしてもリロードが続く。<br>Quick to switch to. Level 2: dashing doesn't interrupt a reload. | 鐵砂的散佈較大。<br>散弾が広く散る。<br>Pellets spread wider. |

### 手槍（`pistol`）

| id | 設計的名字 | 名字 | 日文 | 英文 |
| --- | --- | --- | --- | --- |
| `pistol_silencer` | 消音管 | 悶管 | 消音管 | Silencer |
| `pistol_triple` | 三連機 | 三響 | 三連発 | Triple Shot |
| `pistol_marker` | 標記彈 | 螢光彈 | 蛍光弾 | Glow Rounds |
| `pistol_guard` | 護指 | 傘骨★ | 傘の骨★ | Umbrella Rib★ |

| 名字 | 好處 | 代價 |
| --- | --- | --- |
| 悶管 | 沒被發現時，第一槍會造成硬直，槍聲較小。<br>気づかれる前の1発目は相手をよろけさせる。音も小さい。<br>Before you are seen, the first shot staggers and makes little noise. | 射程比較短。<br>射程が短くなる。<br>Shorter range. |
| 三響 | 長按後放開：連續射擊 3 發。<br>長押しして放すと、3発続けて撃つ。<br>Hold and release to fire three shots. | 後座力比較大。<br>反動が大きくなる。<br>Kicks harder. |
| 螢光彈 | 打中的地方亮三秒，換別把槍打那裡傷害更高。<br>当たった所が3秒光る。別の武器でそこを撃つとダメージが上がる。<br>The spot you hit glows for three seconds. Other weapons do more damage there. | 手槍本身的傷害變低。<br>ピストル自体のダメージは下がる。<br>The pistol itself does less damage. |
| 傘骨 | 近戰打完可以直接接著開槍。<br>近接攻撃のあと、すぐに撃てる。<br>You can fire straight after a melee attack. | 換子彈比較慢。<br>リロードが遅くなる。<br>Slower to reload. |

### 熱刃（`blade`）

| id | 設計的名字 | 名字 | 日文 | 英文 |
| --- | --- | --- | --- | --- |
| `blade_hot_edge` | 燙口 | 燒白 | 白熱の刃 | White Edge |
| `blade_cell` | 蓄電芯 | 黃傘電池★ | 黄色い傘の電池★ | Yellow Umbrella Cell★ |
| `blade_long_grip` | 長柄 | 長柄 | 長い柄 | Long Grip |

| 名字 | 好處 | 代價 |
| --- | --- | --- |
| 燒白 | 第三刀砍過的地方會繼續燒。<br>3撃目で斬った所が燃え続ける。<br>Where the third swing cuts keeps burning. | 揮刀比較慢。<br>振りが遅くなる。<br>Swings slower. |
| 黃傘電池 | 擋一次存一格電，下一刀放出去。<br>1回ガードすると電気が1つたまり、次の一撃で放つ。<br>Each block stores a charge. Your next swing lets it out. | 沒有擋到就沒有電。<br>ガードしないとたまらない。<br>No blocks, no charge. |
| 長柄 | 砍得比較遠。<br>届く距離が伸びる。<br>Reaches farther. | 敵人靠很近時，第一刀比較慢。<br>相手が近いと、1撃目が遅くなる。<br>The first swing is slower when they are close. |

## 2. 身上的改裝

眼睛和腿是凜自己的，所以寫成鏡片、鞋底和鞋跟，都是戴上去、穿上去的。只有右手和左臂盾是機械。

| 位置 | id | 設計的名字 | 名字 | 日文 | 英文 |
| --- | --- | --- | --- | --- | --- |
| 眼睛 | `body_night_eye` | 夜眼 | 貓眼片 | 猫目レンズ | Cat-Eye Lens |
| 眼睛 | `body_gauge_eye` | 量測眼 | 估價鏡 | 鑑定ルーペ | Appraiser's Lens |
| 背脊 | `body_emp` | 電磁脈衝 | 電磁脈衝 | 電磁パルス | EMP |
| 背脊 | `body_overclock` | 超頻 | 超頻 | オーバークロック | Overclock |
| 背脊 | `body_spark_coil` | 點火線圈 | 打火輪 | 火打ち石 | Spark Wheel |
| 右手 | `body_hard_grip` | 硬握 | 老虎鉗 | 万力 | Vise Grip |
| 右手 | `body_ground_hand` | 接地手 | 接地線 | アース線 | Ground Wire |
| 盾面 | `deflect_coat` | 偏折塗層 | 鏡面漆 | 鏡面塗装 | Mirror Coat |
| 盾面 | `extension_plate` | 延伸片 | 加寬板 | 幅広プレート | Wide Plate |
| 盾面 | `light_frame` | 輕量骨架 | 空心架 | 中空フレーム | Hollow Frame |
| 內裡 | `cushion_pad` | 緩衝襯墊 | 輪胎皮 | タイヤのゴム | Tire Rubber |
| 內裡 | `heat_sink` | 散熱鰭片 | 散熱片 | 放熱板 | Heat Fins |
| 內裡 | `reaction_chip` | 反應晶片 | 提醒燈 | 合図ランプ | Cue Light |
| 腿 | `body_quiet_soles` | 靜步腿 | 軟鞋底 | 柔らかい靴底 | Soft Soles |
| 腿 | `body_spring_heels` | 彈簧腿 | 彈簧跟 | ばねのかかと | Spring Heels |
| 外套 | `body_old_jacket` | 原本那件 | 舊外套 | いつもの上着 | Old Jacket |
| 外套 | `body_raincoat` | 雨衣 | 補過的雨衣★ | 繕った雨合羽★ | Mended Raincoat★ |
| 外套 | `body_flak_vest` | 防爆背心 | 防爆背心 | 防爆ベスト | Blast Vest |
| 外套 | `body_collector_coat` | 收帳人的外套 | 黃外套 | 黄色い上着 | Yellow Coat |

| 名字 | 好處 | 代價 |
| --- | --- | --- |
| 貓眼片 | 暗處看得清楚。<br>暗い所でもよく見える。<br>See clearly in the dark. | 被強光照到會白一下。<br>強い光を浴びると、一瞬目がくらむ。<br>Bright light blinds you for a moment. |
| 估價鏡 | 看得到敵人的弱點。<br>敵の弱点が見える。<br>Shows where enemies are weak. | 暗處會更暗。<br>暗い所がもっと暗くなる。<br>Dark places look darker. |
| 電磁脈衝 | 附近的敵人硬直 2 秒，並清除附近的敵方子彈。<br>近くの敵を2秒止め、近くの敵の弾を消す。<br>Stuns nearby enemies for 2 seconds and clears nearby enemy bullets. | 頭目不會硬直。<br>ボスは止まらない。<br>Bosses aren't stunned. |
| 超頻 | 4 秒內，射擊和換彈速度增加 40%，移動速度增加 15%。<br>4秒間、射撃とリロードが40%、移動が15%速くなる。<br>For 4 seconds, shoot and reload 40% faster and move 15% faster. | 結束後有一下子跑得比較慢。<br>終わると、しばらく足が遅くなる。<br>You run slower for a moment afterward. |
| 打火輪 | 滑步會在後面留下一道火。<br>ダッシュの跡に火が残る。<br>Dashing leaves a line of fire behind you. | 連續滑步會燒到自己。<br>続けてダッシュすると自分も燃える。<br>Dash too often and you burn yourself. |
| 老虎鉗 | 丟出去的東西傷害更高。<br>投げた物のダメージが上がる。<br>Things you throw do more damage. | 手上拿著東西時走得比較慢。<br>物を持っている間、歩くのが遅くなる。<br>You walk slower while holding something. |
| 接地線 | 抓著鐵管時可以放電。<br>鉄パイプを握ると放電できる。<br>Send a shock through a metal pipe you are holding. | 踩在水裡會電到自己。<br>水の中では自分も感電する。<br>Standing in water shocks you too. |
| 鏡面漆 | 一般格擋也能反彈子彈。<br>ふつうのガードでも弾を跳ね返す。<br>Normal blocks also reflect bullets. | 擋近戰時消耗比較多。<br>近接攻撃を防ぐと、ガードが多く減る。<br>Blocking melee attacks costs more guard. |
| 加寬板 | 格擋角度增加 30°。<br>ガードの角度が30°広がる。<br>Widens the block angle by 30°. | 格擋時的移動速度降低。<br>盾を構えている間、歩くのが遅くなる。<br>You walk slower with the shield up. |
| 空心架 | 格擋時的移動速度提高。<br>盾を構えたままでも速く歩ける。<br>Walk faster with the shield up. | 比較容易破防。<br>ガードを破られやすい。<br>Your guard breaks more easily. |
| 輪胎皮 | 護盾上限增加 30%，破防硬直縮短 30%。<br>ガードの上限が30%増え、崩されたときの隙が30%短くなる。<br>Increases maximum guard by 30%. Guard break stun is 30% shorter. | 開始格擋的動作變慢。<br>盾を構えるのが遅くなる。<br>Slower to raise the shield. |
| 散熱片 | 護盾開始回復的等待時間縮短 50%，回復速度增加 50%。<br>ガードの回復が始まるまでの時間が50%短くなり、回復が50%速くなる。<br>Guard starts recovering in half the time and recovers 50% faster. | 護盾上限降低。<br>防げる量が減る。<br>Blocks less in total. |
| 提醒燈 | 完美格擋的判定時間延長 0.05 秒，期間盾的邊緣會發亮。<br>ジャストガードの受付が0.05秒長くなり、その間は盾の縁が光る。<br>Extends the perfect block window by 0.05 seconds. The shield's edge glows during it. | 在暗處，敵人看得到那個光。<br>暗い所では、敵にもその光が見える。<br>Enemies can see the light in the dark. |
| 軟鞋底 | 走路沒有聲音。<br>足音がしない。<br>Your steps make no sound. | 滑步比較短。<br>ダッシュが短くなる。<br>Shorter dash. |
| 彈簧跟 | 落地可以馬上再跳。<br>着地してすぐにまた跳べる。<br>Jump again as soon as you land. | 停下來時會滑。<br>止まるときに滑る。<br>You slide when you stop. |
| 舊外套 | 沒有特別的效果。<br>特別な効果はない。<br>No special effect. | — |
| 補過的雨衣 | 電擊傷害比較低，下雨時腳步更小聲。<br>電撃のダメージが減る。雨の中では足音が小さくなる。<br>Less shock damage, and quieter steps in the rain. | 比較容易著火。<br>火がつきやすい。<br>Catches fire more easily. |
| 防爆背心 | 多一格生命。<br>体力が1つ増える。<br>One more health. | 滑步比較短。<br>ダッシュが短くなる。<br>Shorter dash. |
| 黃外套 | 沒有先出手，收帳人就不會攻擊。<br>こちらから手を出さなければ、取り立て屋は襲ってこない。<br>Collectors leave you alone until you attack. | 認識的人會被嚇到。<br>知り合いが怖がる。<br>People who know you get scared. |

設計沒有寫代價、這裡補上的十個：估價鏡、超頻、老虎鉗、接地線、鏡面漆、加寬板、空心架、輪胎皮、散熱片、提醒燈。做的人覺得不合適可以換，但一定要有代價。

## 3. 四個孤品的來歷

看東西的時候才會讀到。

| 孤品 | 在哪裡拿到 | 來歷 |
| --- | --- | --- |
| 吊車簧 | 第二章裝卸場，停用的吊車 | 從一台停用的吊車椅子底下拆下來的。椅背上刻著一個「桐」字，旁邊有掛帽子的鉤子，鉤子是空的。<br>動かなくなったクレーンの座席の下から外したもの。背もたれに「桐」と彫ってある。横に帽子掛けがあるが、何も掛かっていない。<br>Taken from under the seat of a crane that no longer runs. “Paulownia” is carved into the backrest. There is a hook for a hat beside it, and nothing on the hook. |
| 黃傘電池 | 第二章，打完阿勇 | 從阿勇的裝甲背後拆下來的。蓋子裡面貼著一張小小的黃傘貼紙，貼得很歪。<br>勇の装甲の背中から外したもの。ふたの裏に、黄色い傘の小さなシールが斜めに貼ってある。<br>Taken from the back of Yong's armor. Inside the lid is a small sticker of a yellow umbrella, stuck on crooked. |
| 傘骨 | 第四章病房，鷺親手給她 | 鷺的傘在市集又斷了一根傘骨。她把那根彎一彎，綁在凜的槍上，上面還纏著一小塊傘布。<br>鷺の傘の骨が、市場でまた一本折れた。鷺がそれを曲げて、凛の銃に結びつけた。傘の布が少し巻きついたままだ。<br>Another rib of Egret's umbrella broke at the market. She bent it and tied it to Rin's gun. A scrap of the umbrella cloth is still wrapped around it. |
| 補過的雨衣 | 第五章，老K忘了這件雨衣之後 | 碼頭工人拿來當的，老K把袖子補了兩次。標籤還在口袋裡，主人來了要還他。<br>港の作業員が質に入れたもの。袖は老Kが二度繕った。札はまだポケットにある。持ち主が来たら返すこと。<br>A dockworker pawned it. Old K mended the sleeve twice. The tag is still in the pocket. It goes back when the owner comes. |

鷺給傘骨時說：「反正傘也修不好了，這根給妳，手指頭才不會被打到。」<br>「どうせこの傘はもう直らないから、これあげる。指を守れるよ。」<br>“The umbrella's past fixing anyway. Take this one. It'll keep your fingers safe.”<br>這是她最後給凜的東西，當下不要提。

## 4. 台詞

藤叔：日文「藤（ふじ）」，英文 Rattan。日文自稱「俺」，說話直接，不求人原諒。人物設定：52 歲，以前替收帳的拆別人的機械手腳抵債；有個忘了這件事的人跑來問他「師傅，你有沒有看到我的手？」，他隔天就不做了，現在一隻一隻還給人家。左手少兩根指頭，自己做了兩根接上去。

### 第二章，第一次去攤子

攤子上面掛著六隻手腳，每一隻都綁著寫了名字的布條。布條上的字照美術規則抹成線條。

| 誰 | 中文 | 日文 | 英文 |
| --- | --- | --- | --- |
| 藤叔 | 妳右手轉的時候有聲音，裡面進水了。坐下來，我幫妳擦乾。 | 右手、回すと音がするぞ。中に水が入ってる。座れ、拭いてやる。 | Your right hand makes a noise when it turns. There's water in it. Sit down, I'll dry it for you. |
| 凜 | 擦一下要多少錢？ | 拭くだけでいくら？ | How much just to dry it? |
| 藤叔 | 擦乾不用錢，換零件才要。這條線是老K接的吧？接得好醜。 | 拭くのはただだ。金をもらうのは部品を替えるときだけ。この線、老Kがつないだんだろ？ ひどい出来だな。 | Drying's free. I only charge for parts. Old K did this wiring, right? It's ugly. |
| 凜 | 上面掛的那些手，都是要賣的嗎？ | 上に掛かってる手、全部売り物？ | Are those hands up there for sale? |
| 藤叔 | 那些不賣，那是我以前幫收帳的從人家身上拆下來的。 | あれは売らない。昔、取り立て屋に雇われて、俺が人から外したやつだ。 | Those aren't for sale. I took them off people, back when I worked for the collectors. |
| 凜 | 那你現在掛出來幹嘛？ | じゃあ、なんで今さら掛けてるの？ | So why hang them up now? |
| 藤叔 | 等他們來拿啊。有的人死過一次，醒來就不記得手是被我拆走的。 | 取りに来るのを待ってるんだよ。一度死んだやつは、目が覚めたら、俺に手を外されたことを覚えてない。 | So they can come and get them. Some of them died once and woke up not remembering I took their hand. |
| 藤叔 | 要賣的都在下面這個箱子，妳自己翻。 | 売り物は全部この下の箱だ。自分で見な。 | Everything for sale is in this box down here. Have a look. |
| 藤叔（之後再去） | 手借我聽一下。……沒有聲音，很好。 | 手、ちょっと聞かせてくれ。……音はしないな。よし。 | Let me listen to that hand. …No noise. Good. |

### 第六章，搬到當舖後院避水

只帶了工具和兩隻手過來。兩隻手上各綁了三張一樣的標籤，都是老K的字，不用台詞。

| 誰 | 中文 | 日文 | 英文 |
| --- | --- | --- | --- |
| 凜 | 你的攤子呢？ | 店はどうしたの？ | What happened to your stall? |
| 藤叔 | 淹掉了，箱子裡的零件我搶回來一半。這兩隻我先搬的。 | 水に浸かったよ。箱の部品は半分だけ持ち出せた。この二本は最初に運んだ。 | Flooded. I got half the parts out of the box. I carried these two out first. |
| 凜 | 上次不是還有六隻？ | この前は六本なかった？ | Weren't there six last time? |
| 藤叔 | 四隻還掉了。有一個還問我，他要付我多少錢。 | 四本は返した。一人は、いくら払えばいいかって俺に聞いてきたよ。 | I gave four back. One of them asked how much he owed me. |
| 藤叔 | 老K早上來問我三次，這兩隻要當多少。我每次都說這是人家的，他就去拿標籤給我寫。 | 老Kが今朝、この二本をいくらで質に入れるのかって三回聞きに来た。人のものだって毎回言ったら、そのたびに札を持ってきて書かせるんだ。 | Old K came three times this morning to ask how much I wanted for these two. Every time I told him they belong to someone, and he went and got me a tag to fill in. |
| 凜 | ……下次他再問，你叫我過來。 | ……今度また聞きに来たら、私を呼んで。 | …Next time he asks, come and get me. |
| 藤叔（紙條，老K跌倒那一段之前） | 出去還東西，明天回來。要修的先放桌上。 | 届け物に出ている。明日戻る。直す物は机に置いておいてくれ。 | Out returning something. Back tomorrow. Leave repairs on the table. |

### 第一章結束，離開麵攤走回當舖的路上（電話亭）

用無線電講，不停下來。隔天早上就能用。凜是自己走過去的，電話只是問燈哪條路沒有人：到的時候不說歡迎回來，不出收據，也沒有醒來的光。

| 誰 | 中文 | 日文 | 英文 |
| --- | --- | --- | --- |
| 燈 | 我把電話亭的線接好了。妳拿起話筒跟我說要去哪裡，我幫妳看哪條路沒有人。 | 電話ボックスの線、つないだよ。受話器を取って行き先を教えて。人のいない道を探すから。 | I got the phone booth lines connected. Pick one up and tell me where you're going, and I'll find you a road with nobody on it. |
| 凜 | 打一次要多少錢？ | 一回いくら？ | How much per call? |
| 燈 | 不用錢啦，我偷接的要怎麼跟妳收。妳到了要記得掛電話，我才知道妳到了。 | いらないよ。勝手につないだ線でお金は取れないって。着いたら受話器を戻してね。着いたってわかるから。 | It's free. I can't charge you for a line I'm stealing. Hang up when you get there, so I know you made it. |
| 燈（第一次到了、掛上話筒） | 好，我知道妳到了。 | うん、着いたんだね。 | Okay, you made it. |
| 燈（打架或被追的時候） | 妳後面還有人在追，先不要打給我啦。 | まだ後ろから追われてるよ。電話はあとにして。 | Someone's still chasing you. Call me later. |
| 燈（鎖住的房間、劇情還沒走完） | 妳那邊還沒弄完吧？弄完再打給我。 | そっち、まだ終わってないよね？ 終わったらかけて。 | You're not done there yet, right? Call me when you are. |
| 電話錄音（燈不在線上，例如第八章） | 線路忙線中，請稍後再撥。 | ただいま回線が混み合っています。しばらくしてからおかけ直しください。 | All lines are busy. Please try again later. |

## 5. 還要跟著改的

- 在哪一座掛上話筒，就登記在哪一座；只拿起來看、沒有出發，還是登記在原地。
- 第五章不能用電話亭繞過地下室；第八章洪水夜線路全斷，播電話錄音那一句。
- 地圖上「這裡是復原點，不能直接傳送過去。」那句要拿掉。
- 第六章藤叔在後院，不在櫃台那一間；老K跌倒那一段開始前，他已經出門。
