# 和服の構造を立体へ移す

## 作る服を先に決める
現代の一般的な着付けを出発点にする。時代、用途、仕立て、着る人、家や流派の指定があればそちらを優先。遊びやすさのために短くした裾や誇張した帯は意匠変更として記録する。

| --outfit | 生成する原型 | 追加検討 |
|---|---|---|
| yukata | 前合わせの長着、袖、帯と簡易結び | おはしょり、柄合わせ、帯結び |
| hakama | 袴に入る短縮した身頃、行灯袴風の筒、帯 | 腰紐、脇の開き、襞の実際の折り込み |
| haori | 上記に前開きの羽織と紐を追加 | 衿の返り、乳、脇の襠、袖の収まり |

--sleeve は身長比の袖丈で既定 .25、範囲 .16–.46。裄や腕の長さとは独立。実寸で42cm、身長168cmなら .25。長い袖では腕を下ろした時の地面、帯、持ち物との干渉を検討する。

## 展開と縫合の目印
- 左右各一枚の身頃は前後を肩山で折り返し、後ろを背中心で合わせる。肩山に洋服風の縫い目を追加しない。前身頃の内側に衽を足し、衿を首の後ろから左右へ渡す。掛衿や半衿を描く時は着物側と下に着る襦袢側を区別する。
- 袖山から手を出す袖口までと、袖口の下の閉じた部分を分ける。袖付けの下にある袖側の開きが振り、身頃脇の開きが身八つ口。一般的な女物と男物で開きの扱いが異なる。資料を選んでから辺を縫い合わせる。袖口を筒全体に広げない。
- 測定は背中心から肩先までが肩幅、そこから袖先までが袖幅。合計が裄。袖丈は袖山から袖底まで。身丈と着付け後の着丈を混同せず、腰で折り上げる余りを確保する。
- UVは背中心、脇、衽、袖付けで分割。反物の長手方向を記録し、左右反転で文字や片方向の柄が逆にならないか見る。肩山を通る柄と、縫い目をまたぐ絵羽模様は別々に照合する。

## 着付けの断面
通常の右前は本人の右を先に体へ寄せ、本人の左を上にする。正面の鏡像で判定せず、左肩（+X）から伸びる上前が右腰（−X）へ向かうかを見る。前中心の外から内は帯 → 左上前 → 右下前 → 下着。首後ろの衣紋の抜き方や帯位置は装いごとに決める。帯で締めた区間を先に固定し、余りを帯下や脇へ逃がす。

羽織は前を開き、左右の衿を外へ返し、乳に付けた羽織紐でつなぐ。下の衿の交差が見える幅を残す。羽織を重ねた場合は背中の帯結びの厚みと腕を下げた時の内袖の逃げを確保する。
行灯袴は脚が一つの空間に入る。馬乗袴は左右に分かれるので股の面を設計し直す。前後の襞の本数、腰板の有無、紐の結びは用途を特定してから決める。袴の上端に帯がどう見えるかを横から確認。

## 原型の読み方と改善
wafuku.py は着装時の形を断面から直接作る。shell の各行は高さ、左右半幅、奥行き半径、重なり角。角を負にすると開く。Kimono.Top は上前側の縁、Under は下前側。肩付近では左右の縁を離し、胸元で交差させる。袖は袋、袖口下の閉じ面は Seam。Solidify で布厚を加える。衽と身頃は一体で、背衿、縫い代、裏地、実際の型紙や布物理は未実装。襞は凹凸による近似。裁縫用寸法には使わない。

- 帯下から別の色が水平に飛び出す時は Andon と Kimono、Kimono.Top の同じ高さの断面を測る。内側の半径を布厚込みで収める。
- 袖が板に見える時は袖底の丸み、袖口の前後厚、腕下げ時の重力方向を分けて調整。袖全体を前腕に固定すると袋まで水平に振られる。
- 動かす場合は帯を体幹に、袖山を上腕に追従させ、袖底と裾に独立した変形余地を残す。歩行、跳躍、着地、深い屈曲で前合わせの反転、膝の露出、袖の裏返りを検査する。

## 図解と実物の照合先
- [経産省掲載の浴衣資料](https://www.meti.go.jp/shingikai/mono_info_service/waso_kyogikai/pdf/012_06_00.pdf) — 1頁は合わせ順、2頁は帯、3頁は色分けした布片。模式図を実寸として測らない。
- [小久保和裁研究所](https://kokubowasai.co.jp/freepage_8_1.html) — 前後の部位図と採寸。
- [Folkwear 縫製写真](https://www.folkwear.com/en-gb/blogs/news/sewing-a-japanese-kimono-part-2) — 肩の折りと縫い順。
- [羽織の構造](https://blog.kimonomachi.co.jp/item/coat-haori/9336/)・[袴の仕立て](https://kimono-taizen.com/sitate-hakama/) — 長着と異なる箇所を確認。
- [浴衣の柄合わせと着装の研究](https://www.sciencedirect.com/science/article/pii/S0920548902000090) — 裁断上の柄と着付け後の柄の対応。

## 交差の原因を絞る
同じ衣装を静止、腕を下ろす途中、腕下げ、最大歩幅で比較。布と肌、内袖と外袖、帯と羽織を分けて記録する。静止時から出るなら法線・縫合・ゆとりを確認。途中だけなら肩のウェイト勾配、補助骨と親の二重追従、モディファイア順を比べる。特定の体型だけなら体型キーへの衣装側の追従を確認する。袖底のように体から離れる部分へ最近傍の腕ウェイトをそのまま転写しない。交差数の少なさと、布が不自然に浮いていないことの両方を確認する。

## 着装時の違和感を直す

- 腕が太く見えたら、腕だけ、身頃と袖、全衣装の順に表示する。腕を開いた図で肩山から脇へ下りる袖付けの向きと長さを決める。肩から腕先へ広がる筒に見える時は、身頃との接続を脇まで取り、振りと袖底を手首の下へ垂らす。前後の布がつながる辺と、開いたまま残す辺を区別する。
- 衿は首の後ろから胸の交点を通って腰へ滑らかに流す。首元と胸元で接線が折れないようにし、正面の斜線と横から見た胸の厚みを両立させる。胸囲や衿の開きを変えたら身頃、上前、半衿を一緒に追従させる。脇に意図しない縦線が出たら重複面、法線、材質境界を調べる。
- 袴は前後のひだの幅・折り込み・裾丈・脇の開きを別々に決める。脇から見える身頃の布と肌の割合を左右の側面で確認する。短い行灯袴では、座ったときの前裾と腿の隙間、布の裏、必要な内衣の覆いを着座・蹴り・着地の各姿勢で確認する。
- 帯、肩、髪の結び目など動きの起点を定めてから、たもと、裾、毛先を追う。[跳躍時の検査](../../island-review/references/character.md)で大きく持ち上がる場合も調べる。裾の抑えすぎで足が布を突き抜けていないか、接地後に揺れが残りすぎないかを見る。

## 旅人の行灯袴を検査する

帯から下を一つの空間として扱う。脚を前に出したときに後ろ裾を引き込まず、脚を引いたときは後ろを押すことを確認する。手順はリポジトリ直下で実行。原本を保存し直さない。

1. `art/previews/ThreeViews.jpg` と `LiteSleeves.jpg` で正面・側面・背面と袖付けを確認。Blender 4.3.2 で `scripts/cloth_pattern.py` の手順に従い、フレーム1の評価済み袴と左右のガイドを確認する。再生成時は隔離したコピーを使う。このスクリプトは `avatar/cloth_pattern.gd` を書き出す。ガイドは一時生成で、原本での手塗りではない。
2. Blender で表示を分ける場合は、服を着た全身を残し、断面用に袴だけを複製。脚そのものを表示せず、Thigh の頭から Knee の頭までを半径82 mm、膝下を68 mmのカプセルで描く。Cloth.SKIRT_L/R の最上段5点（Pin）と下4段（Free）を色分け。元の袴は厚みを含む閉じた面なので、物理用に直接細分化せず、帯を固定し前後中央を共有する一重の筒を別に作り、各LODの内外面を同じ筒に対応付ける。
3. Godot 4.8で下記を実行。帯を固定し左腿だけを前後0.46 rad振る。30/60/90 Hz、両LODで最初の1秒を静置、1.5秒で前、2.5秒で後ろ、4秒で収束を確認。`SWEEP` の単位は膝Zがm、後ろ裾と前裾の初期位置からの変位がmm。正が前方。

```sh
godot --headless --import
godot --headless --fixed-fps 60 --script "$PWD/.agents/skills/island-wafuku/scripts/sweep.gd"
```

- free は脚のカプセル補正を止め、布へ脚の動きを渡さず、布の座標を保って脚だけを実角度に戻す。裾に残る直接の脚ウェイトを検出する対照。
- guide は脚を動かしたままカプセル補正だけを止め、接近時の姿勢補正と骨の追従を残す。
- full は通常の接近補正とカプセル補正を両方使う。guideとの差が小さければ、主な押し出しは骨の姿勢補正に由来する。完全な布衝突とは区別する。

4. 実際の歩行・急転・跳躍は `TRAVELER.md` の両LODの三角形検査を併用。脚、袖、鞘、布同士を分け、停止後の収束と可視のひだの折れを同じカメラで比較。直接転写を試すときは、左右各5×5のガイドの静止時との差を、静止高さと楕円の角度で双線形補間して骨盤座標の頂点に加え、脚の三角形との交差を比較する。粗いガイドを無条件に描画面へ転写しない。

### 帯で留めた一枚の筒を検査する（実験モード）

1. Lite 原本は編集せず、TRAVELER.md の手順で両 GLB の範囲表を作る。下のコマンドはリポジトリのルートで実行する。出力先は既存ファイルを避ける。
2. 次の例は左脚を前に出したコマ。Blender 4.3.2 で生成した作業用コピーを開き、Cloth.Tube の WaistPin を選択すると、帯の一周24点が分かる。下8段は自由。脚のワイヤーは比較する実メッシュで、ゲーム内の近似接触面とは異なる。skirt の表示を切り替え、筒と表裏のひだの間隔を確認する。

```sh
godot --headless --import
godot --headless --fixed-fps 60 --script tests/tube.gd -- --tube
godot --headless --fixed-fps 60 --script tests/pleats_reel.gd -- --poses 60 0 --tube > build/ring.log
blender -b --factory-startup -Y --python-exit-code 1 -P .agents/skills/island-wafuku/scripts/tube_view.py -- build/ring.log 34 Traveler "$PWD/build/study.blend"
blender -b --factory-startup -Y --python-exit-code 1 -P scripts/cloth_contacts.py -- avatar --tube --whole build/ring.log
```

3. 通常距離は TravelFar を指定。sleeve を表示して ExistingSleeveControl をウェイトペイント表示すると、身頃と袖を含む一体の部品のうち既存の補正骨が効く領域を調べられる。これは切断線ではない。次の独立化では肩・袖口の縫い線を別々の閉ループとして指定し、両面を共通の布座標へ投影し、肩と手首に固定する。現在は袖を切っていない。
4. これはシミュレーション後の形を確認する派生コピー。Blenderのペイントを読み戻す仕組みはない。格子や帯位置は avatar/tube.gd、対応する座標式は scripts/cloth_contacts.py と tube_view.py で管理する。脚の影響だけを無効化した固定帯テストと、全域・従来範囲の両方の検査を行う。--whole を外すと従来範囲。

### 独立した小袖も重ねて検査する

`--tube` は袴だけ、`--kosode` は袴と左右の垂れ袖を独立させた派生版。通常の起動ではどちらも無効。Android CI の avd プリセットは後者を使う。上の範囲表を作ってから実行する。

```sh
godot --headless --fixed-fps 60 --script tests/kosode.gd -- --kosode
godot --headless --fixed-fps 60 --script tests/pleats_reel.gd -- --poses 60 0 --kosode > build/pockets.log
blender -b --factory-startup -Y --python-exit-code 1 -P .agents/skills/island-wafuku/scripts/tube_view.py -- build/pockets.log 34 Traveler "$PWD/build/pockets.blend"
blender -b --factory-startup -Y --python-exit-code 1 -P scripts/cloth_contacts.py -- avatar --kosode --whole build/pockets.log
```

- Blenderで派生コピーを開き、Cloth.Pocket.L / R の SeamPin を選択。上段6点が袖の取り付け線、下の7段が自由点。sleeve は身頃も含む。GridShare をウェイトペイント表示すると、人体から独立した割合が見える。赤は格子100%、青は元の骨、途中は接続帯。
- 実際の肩の縫い目でメッシュを切断していない。元の小袖の連結を保ち、手首開口部と肩は元の変形に残す。左右非対称の取り付け線と幅は avatar/kosode.gd の seam / span / coordinate が定義する。座標式を変更したら cloth_contacts.py と tube_view.py の対応式も更新し、両LODを確認する。派生コピーでのペイントはゲームに自動反映されない。
- 同じ入力の撮影は `godot --disable-render-loop --disable-vsync --fixed-fps 60 --resolution 960x540 --script tests/kosode_reel.gd -- --kosode`。build/kosode の退避後に --tube に変えて比較する。肩からのねじれ、手の反転・急停止、鞘の裏、裾と袖の交差を別々に見る。

### 一体の原型を残して着装を分ける（--wafuku）

最初に原本の三面図と袖付け、脇の開き、衿の交点を確認する。着る人の左を外側にし、背中心から両脇へ布が続くようにする。脇から見える部分まで小袖の下層で覆う。行灯袴は股を分けず、ひだを左右の脚に割り当てない。

1. リポジトリ直下で下の手順を実行する。作業用の出力先は未使用の名前にする。原本や配布用 GLB は書き換えない。
2. Blender の Outliner で Kosode.BodyAndSleeves と skirt、collar、under、Obi、tieL/R、Kosode.FittedLining を個別に表示する。hips のワイヤは下層と同じ位置。実行時は下層だけを描画する。arm、leg、weapon は交差検証用の実形状で、物理計算は近似接触面を使う。
3. Cloth.Migoro を編集モードにし、頂点グループの ObiPin、ShoulderPin、OkumiOuter、OkumiInner、BackCentre を順に選択。Cloth.Pocket の SeamPin は袖付け全体ではなく、手首に連なる垂れ袖上辺。Cloth.Tube の WaistPin は左右を一周する。WrapShare、PocketShare、PleatShare は表示用メッシュに作用する割合で、固定の強さとは逆。
4. 形を調整する場合は rest 版の Cloth.Migoro と Cloth.Himo.L/R の自由点だけを 15 mm 未満動かす。並び・点数・固定点は維持し、オブジェクトモードで別名保存する。export_wrap.py はその .blend の隣に wrap_edit.json を新規作成する。内容を点検して scripts/wrap_edit.json として採用し、wrap_pattern.py を再実行する。意図した差だけか確認し、両 LOD の再撮影、接触試験まで行う。ガイドはメートル単位。固定列と拘束はコードで定義し、グループの塗り直しや Blender の Cloth 設定は読み戻さない。袖と袴の格子編集は kosode.gd と tube.gd および検査側の対応式を併せて変更する。

```sh
mkdir -p build
blender -b --factory-startup -Y --python-exit-code 1 -P scripts/traveler_glb.py -- --contact-map
python3 scripts/wrap_pattern.py
tools=.agents/skills/island-wafuku/scripts
blender -b --factory-startup -Y --python-exit-code 1 -P "$tools/tube_view.py" -- rest 0 Traveler build/rest.blend
blender -b -Y build/rest.blend --python-exit-code 1 -P "$tools/export_wrap.py"
godot --headless --fixed-fps 60 --script tests/pleats_reel.gd -- --poses 60 0 --wafuku > build/poses.log
blender -b --factory-startup -Y --python-exit-code 1 -P "$tools/tube_view.py" -- build/poses.log 110 TravelFar build/landing.blend
blender -b --factory-startup -Y --python-exit-code 1 -P scripts/cloth_contacts.py -- avatar --wafuku --layers --whole build/poses.log
```

検査用 Blender コピーは可動範囲と接触の点検用。頭髪、顔、撮影用スタジオや原本の材質は複製しない。姿勢の比較には Godot で tests/wafuku_reel.gd を 960×540、--fixed-fps 60 --disable-render-loop で実行する。末尾の -- --kosode と -- --wafuku を切り替え、build/wafuku を都度別名にして保存する。

参考にした構造は [Victoria and Albert Museum](https://www.vam.ac.uk/articles/kimono) の左右の重なりと帯、[着物の部分名称](https://www.kimonoculture.com/elearning/104_bubunmeisho/) の衽・袖付・袖口、[精選版 日本国語大辞典ほか「行灯袴」](https://kotobank.jp/word/%E8%A1%8C%E7%81%AF%E8%A2%B4-429624) の股仕切りのない形。寸法・型紙・画像・コードは転載していない。

#### 袖付けと袴のガイドを戻す手順（1c9824e の次の版）

上記手順の4を拡張。新しい rest コピーで作業する。袖と袴も座標・補助固定を戻せる。

1. Cloth.Migoro の Sodetsuke.L と Sodetsuke.R が身頃と袖の張力を交換する点。左右とも前後各1点。既定は88・90、98・100。同じ列で上下1段まで動かせる。元の点をグループから外し、隣の段に割り当てる。既定の左前の点なら88→67。強さは0.5を超えるものを採用する。
2. Cloth.Tube の WaistPin 24点、各 Cloth.Pocket の SeamPin 6点は位置を5 mm未満調整可能。固定列の所属は維持する。自由点は元位置から9 mm未満。SoftPin を0〜0.85の範囲で塗ると、自由点が休止形状に戻る力が増える。体の骨に固定はしない。Unedited 属性と頂点順・点数を保持する。ガイド面と表示用の布の距離を見て調整する。
3. 新規フォルダに別名保存し、オブジェクトモードで上記の export_wrap.py を実行する。出力の wrap_edit.json と guide_edit.json を確認し、それぞれ scripts/ に置いて python3 scripts/wrap_pattern.py を実行。既存ファイルは上書きしない。出力の avatar/wrap_pattern.gd と両 LOD の画像、BVH を再確認する。rest 以外のコピーからは書き戻せない。手順確認では右袖9番を3 mm移動して SoftPin 0.3、腰22番を1 mm移動し、88→67とともに生成結果を確認。これらは取り込みテスト専用で既定版には含めない。
4. 固定列の増減や格子の分割数、接触面や縫い代の変更は引き続きコード側で行う。表示用の三角形を切り直す工程とは別。体の原本は変更しない。

`blender -b --factory-startup -Y --python-exit-code 1 -P scripts/cloth_sight.py -- build/poses.log` は60 Hz開始0の確認用。四方からの SIGHT と、連続メッシュの縫い合わせ帯を除外した身頃と袖の BOUNDS を出力。カメラ遮蔽や見え方はゲームの録画で別途点検する。肩上げ単独の撮影は `godot --disable-render-loop --fixed-fps 60 --resolution 960x540 --script tests/wafuku.gd -- --wafuku --inspect` で build/shoulder*.jpg に保存。

### 脇下を検査する

身頃の袖付け、袖口の開き、上腕の上側は支え。袖下は下袋の格子に加えて
avatar/kosode.gd の underarm() がバインド座標から両面の余りを生成する。
この追加分は Blender の SoftPin で直接ペイントする領域ではない。
左右の腕の軸や開口の寸法を変更した場合は scripts/cloth_contacts.py の
gusset 対応も同期し、TRAVELER.md の lift 比較で脇・肘・袖口の上下、
0度と90度の保持、戻し、前後振りを両LODで再検査する。

現行の袖下は --bag で検査する。脇下の9列×5段は make_bag() の寸法から生成し、
既存の袖先6列×8段と hang() でつなぐ。Blender で編集できるのは従来の身頃、
袖先、袴ガイドの対応点。新格子を原本に書き込まず、形状やピンの自動再取込も行わない。
開口位置を直す際は palm() の材料点と手のローカル座標も両LODで照合すること。

## 反物から型紙と物理面を作る

- 座標の単位と経糸・緯糸、縫い代を除いた縫合長を平面で確定する。対応辺の長さと向きを照合してから着装する。立体のUVは柄配置の資料として扱い、裁断寸法の実測と区別する。
- 袖は一枚を袖山で折る。袖底と袖口下は縫い、袖口と振りを開ける。袖付け止まりと身八つ口を記録する。上腕・肘のゆとりは姿勢ごとの断面で測り、袂全体を手首へ寄せず重力で垂れる範囲を残す。
- 四角格子を計算用に三角化する場合は材質の辺長、面積、斜め方向の拘束を保つ。表裏を同じ中立面から転写し、縫い目・開口をまたぐ誤対応を近遠の両表示で検出する。
- 衝突がある場合は腕と支持点の時刻、拘束同士の残差、薄い三角形と面の交差を先に確認する。内側の減衰は相対速度、空気抵抗は相対風で判断する。固定・全体剛性・肌の隠蔽で異常を覆わない。
- 袖口から見える腕と布の途中を突き抜けた腕を区別する。反転や連続ジャンプの前と静止後を同じ姿勢・照明で撮影し、一時的な皺、伸び、残った巻き込みを比較する。[D試験の実装と検証](../../../../tools/cloth/native/README.md)

### ゲーム用原本から通常試用版まで

`art/Traveler-Game-Master.blend` を編集し、Blender 4.3.2で
`bash tools/single_humanoid/export-master.sh art/Traveler-Game-Master.blend OUTPUT`
を実行する。骨格・ウェイト・表裏の対応・近遠LOD・見た目を検証し、
`art/game-master/` のGLBと布データ、manifestをまとめて更新する。
Tailored Dの立位、固定した肘曲げ、急反転、二段ジャンプ後を確認する。
共有した縫い目が閉じていても、袖の途中から腕が見える場合は布面の貫通を
調べる。Blenderとゲームの輪郭が違って見える場合は、まずGodot内で
カメラ・照明・姿勢を固定して物理演算前後を比べる。詳細は
[原本と出力手順](../../../../docs/traveler-master.md)と
[見え方の比較](../../../../docs/tailored-d-visual-parity.md)を参照。
