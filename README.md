# IslandLife • Android 試作
## 0.18 端末試験

1. Android 7.0 以降、ARM64、OpenGL ES 3.0 対応端末を使用。署名済み試験 APK を端末へコピーし、ファイル管理アプリで開く。必要ならそのアプリだけにインストールを許可し、終了後に戻す。同じ試験鍵の旧版は上書き更新。署名不一致時はデータを消さず中止する。
2. 機内モードで縦・横それぞれから起動。左下で移動、右側の空き領域でスワイプ、2 本指でズーム。Dash で走り、Jump で跳ぶ。広場から右斜め前の木で停止し、To plaza で戻る。Licenses はオフラインで表示できる。
3. 端末の自動回転を有効にして移動中に縦横を往復。指を離して停止すること、ホーム画面へ移って回転し復帰しても位置と視点が保たれること、画面端が欠けないことを確認。OS によるプロセス終了後は広場から再開する。
4. Stats で直近約 2 秒ごとの平均 fps と 1 フレームの壁時計時間を表示。再タップで消す。記録・外部送信なし。Detail で Low（Android 初期値）と High を切替。Stats の表示中も移動できる。
5. 端末名・OS・画質・向き、タップから操作可能までの秒数、村・西の森・北の展望台・南の桟橋で各 30 秒後の表示を記録。10 分歩いた後も比較し、発熱・引っ掛かりを確認。開発用 PC がある場合は `adb shell dumpsys meminfo org.islandlife.prototype` の TOTAL PSS も記録。目標は初回 10 秒以内、30 fps 以上、メモリ 1 GB 以内。実機では未検証。高速なアプリ切替や OS による描画面の再生成、斜面での足滑り、髪と衣装の接触は重点確認項目。
6. Dash 走行から両指を離し、すぐ逆方向へ歩き直す。足が一瞬で入れ替わらず、重心と袖が追いつくことを横から確認。着地直前の Jump は短いタップで有効、OS がタッチをキャンセルした場合は無効。

## 開発環境

Android 動作確認用。Godot 標準 4.8.stable.official.6b1d9928d、Compatibility、Temurin JDK 17、Linux x86_64。
[公式配布](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)の Linux エディターを godot として PATH に配置。同版 export_templates.tpz の templates/android_debug.apk と android_release.apk を `$XDG_DATA_HOME/godot/export_templates/4.8.stable/` に展開（XDG の既定は ~/.local/share）。Android SDK に cmdline-tools/latest、platform-tools、platforms;android-36、build-tools;36.1.0 を導入。JAVA_HOME と ANDROID_HOME を設定し、Godot の Editor Settings → Export → Android でも指定。非 Gradle 出力。設定例は .github/workflows/android.yml 参照。

準備済み Cloud ではリポジトリ直下で以下を実行。

```bash
source ../.godot-dev/activate.sh
export ANDROID_HOME=$GODOT_TOOLS/sdk JAVA_HOME=$GODOT_TOOLS/jdk
scripts/check.sh apk
xvfb-run -a godot --audio-driver Dummy --script tests/smoke_test.gd
"$ANDROID_HOME/platform-tools/adb" install -r build/IslandLife.apk
```

build/ に APK、SHA256SUMS、commit.txt、tests.log。APK を ARM64 端末へ直接転送してファイルからインストールする場合は該当アプリのインストール許可を終了後戻す。機内モードで IslandLife を起動。操作は下記参照。
Godot 自動生成の試験鍵はリポジトリ外。同じ環境の同じ鍵のみ上書き更新可。CI は実行ごとに試験鍵を生成し終了時に破棄。削除時は保存データも消える。継続配布前に固定試験鍵を保護された Secrets に設定すること。
同一リポジトリの PR と既定ブランチの手動実行で APK を一時生成して署名・ABI・SHA-256 を確認。APK、署名鍵のアップロードなし。

[旅人の来歴・再生成・検査](TRAVELER.md)を参照。外部音楽なし。Godot および同梱ライブラリの表記は [Godot License](https://godotengine.org/license/) を参照。

## オフラインのライセンス表示

機内モードで起動し、左上の **Licenses** を開く。Godot Engine 4.8-stable (official)、ソースのハッシュ、Godot の著作権・許諾文を確認。上にスワイプすると COMPONENTS AND COPYRIGHTS にファイル、権利者、適用ライセンス、LICENSE TEXTS に各原文が続く。末尾の Zlib までスクロール可能。**Close** でゲームに戻る。

- `scripts/check.sh` は固定版の Engine.get_version_info、get_license_text、get_copyright_info、get_license_info から GodotNotices.txt を生成。ローカルで直接起動しファイルがない場合も同じ API から画面を構成する。
- スモークテストはタップで画面を開き、104 件の構成要素の名称・著作権・適用ライセンスと 19 種類のライセンス原文、バージョン、Godot 本文、スクロールと閉じる操作を確認。エンジン更新時は件数を再確認する。描画実行では build/licenses.png と build/licenses-end.png も保存する。
- `scripts/check.sh apk` は APK の assets/GodotNotices.txt と生成物をバイト比較し、表示スクリプトの収録を確認する。実機での表示確認は別途必要。

## Phase 3 操作確認

左下のスティックで歩き、右側の空き領域でスワイプすると視点が回り、右側の 2 本指でズーム。Dash を押しながら移動すると走り、Jump で跳ぶ。北の山道で傾斜、斜め前の果樹で衝突を確認。右上の To plaza で広場に戻る。移動中にホームへ移って復帰する、または端末を回転して、指を離した後に動き続けないことを確認する。

- scripts/check.sh は main.tscn 経由でタッチ、複数指の独立、物理挙動、入力の解除とライセンスを検証。Linux の描画は上記 xvfb-run で build/village.png に保存。
- 同一リポジトリの PR と main の手動 CI は ARM64 の検査後、別パッケージ org.islandlife.ci の Android CI プリセットを x86_64 専用に出力する。API 35 の KVM AVD と SwiftShader（ANGLE 経由の swangle）で adb のスワイプとタップ、移動・停止、ジャンプ、ホームからの復帰を確認。APK や鍵のアップロードなし。フォークの PR は高速なヘッドレス検証のみ。
- 配布用 org.islandlife.prototype は ARM64 専用。AVD の結果と実機のマルチタッチ・性能・上書き更新は別に検証する。

## 島と歩行ルート

起動時は中央の広場から北を向く。正面の坂道を上ると標高約 28 m の展望台。左の道は西の森、右は東の花畑、後ろは南の砂浜と桟橋。浅瀬で移動を制限する。家は外観のみ。

- `island.tscn` の Plaza、Homes、Trails で開始位置、6 軒と道の経由点を管理する。1 単位は 1 m。地形の基準半径は 142 m。海岸は角度で変化する。高さのサンプル間隔は 2 m。地表と地面の衝突判定は同じ三角形を使う。
- `island.gd` の regenerate は Generated のみを作り直す。シード 981244 で樹木 246 本と岩 40 個を配置し、手動配置の広場の木 2 本と浜の岩 8 個を加える。試行上限 8000。急斜面、道、村、海岸線、展望台、既存の配置を除外する。木は区画ごとの MultiMesh と遠景用メッシュ、草花には描画距離の制限を使用する。
- `scripts/check.sh` は `tests/routes.gd` を含む。再生成の一致、固定ノードの保持、重複・接地、各エリアへの往復、桟橋端・家の衝突・海の制限、復帰を検査。生成一覧は build/layout.json に出力する。
- `xvfb-run -a godot --audio-driver Dummy --script tests/views.gd` で村・展望台・砂浜・森・花畑を縦横で描画し build/ に保存。各視点で 10 フレームの所要時間、ビューポートの CPU・GPU 計時、描画回数、プリミティブ数、エンジンの静的メモリを出力。ソフトウェア描画はスマホの実測値とは異なる。AVD は起動直後の FPS とプロセスのメモリを CI ログに記録する。

### 素材台帳

頭部、首、手、上衣の原型を除き本作で制作。外部音楽、購入素材なし。第三者向けの独自素材の再利用許諾は別途定める。

| 対象 | 生成元 |
|---|---|
| 海岸、道、地形、水面、空 | terrain.gd、coast・tide・sky の gdshader、Godot 組込み FastNoiseLite |
| 住居、庭、ベンチ、灯具、桟橋、展望台 | craft.gd、village.gd、island.gd |
| 植物、樹冠、岩 | flora.gd と landscape.gdshader |
| 冒険者、操作 UI、アイコン | avatar の各スクリプト、main.gd、art.gd、controls.gd、icon.svg |

俯瞰確認は `xvfb-run -a godot --audio-driver Dummy --script tests/overview.gd`。撮影用の平行投影カメラで霧と HUD を非表示にし、遠景の樹木と草花を全域に表示する。通常の歩行画面は tests/views.gd を使用する。

展望台は板 28 枚を覆う連続した床で支え、進入路からの段差は 1.8 cm。ルート試験では坂から北側の手すりまで進んで戻る。桟橋と Aster の玄関も往復し、各物理フレームの接地、床面からの足元の高さと急な落下を検査する。tests/views.gd は手すりの手前も撮影する。

## 旧版の記録（0.15 までのモデル）

現行版は [旅人のゲーム用データ](TRAVELER.md) を参照。以下は旧モデルと旧試験の記録。

髪を含めて約 1.80 m。生成りの羽織、朱の帯、藍の袴、花の髪飾りを着けた旅人。背負った刀は装飾用。Phase 3 の原型と動作を本作で作成。島と衝突カプセルは従来通り。主人公の外見は固定。

- avatar/traveler.gd の Skeleton3D に 17 本の骨（結い髪と羽織の裾を含む）。loft.gd が断面から生成したメッシュを共通 Skin に割り当て、髪飾りは HeadSocket に固定。portrait.gd は顔・髪・髪飾り、outfit.gd は身体・服・羽織の裾と鞘・ボトムス・靴を生成。カメラアーム長 4.3 m 超で簡略化し 3.9 m 未満で戻す。
- motion.gd が生成する 4 クリップを AnimationTree で補間。実移動速度に応じて再生速度を調整し、接地面から足首を補正する。段差をまたぐ左右独立の接地判定や布の物理計算はなく、急な段差や屈伸でずれや衣服の干渉が残り得る。
- scripts/check.sh の tests/rig.gd でボーン、ウェイト、遠近切替、歩行・走行・ジャンプ・着地、足裏とカプセルを確認。描画確認は下記。接写は確認用の画角。動画用連番は固定タイムステップで実行するため性能測定には使わない。
- AVD のソフトウェア描画は前段階の起動直後に 2 fps で大幅な改善が必要。実機測定は未実施。影、葉の透過、地形、遠景、描画解像度と画質設定を比較予定。

```bash
xvfb-run -a godot --audio-driver Dummy --fixed-fps 60 --script tests/character_views.gd
xvfb-run -a godot --audio-driver Dummy --fixed-fps 30 --script tests/reel.gd
```

## 主人公の原型と利用条件

[MakeHuman Community MPFB2](https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc/src/mpfb/data) の Data Collection AB、Joel Palmius、Jonas Hauquier、MakeHuman contributors による資産を利用。[ライセンス C・D](https://github.com/makehumancommunity/mpfb2/blob/30c159e4632ce72a6c0c6ec9650987cf432608cc/LICENSE.md) と [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) により改変・商用利用・再配布・ソース収録・APK 収録可、必須帰属表示なし。Licenses 画面にも出典を記載。アドオンのプログラムと全身原型は含めない。

| 元データ（上記 data 以下） | SHA-256 |
|---|---|
| 3dobjs/base.obj | 8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c |
| targets/macrodetails/asian-female-young.target.gz | ee17da733288434e5b6fa120497f1fa6e72bf7faad5d694b0431d7275139170d |

頭と首を切り出し、表情・首の寸法を調整。スムーズ法線、肌・頬・唇・まぶたのマスク、近景 8676 面・遠景 1474 面を avatar/head.tres に保存。通常のビルドで元データは不要。再生成する場合は上記 2 ファイルをリポジトリ外の同じディレクトリに置き、NumPy 付き Python で `python scripts/head.py /path/to/assets`。

## Phase 5 固定主人公と画面回転

開発時も配布時も高結びの主人公に固定。旧版の外見データを読み書きしない。CI 用の別パッケージで旧設定を入れて起動し、固定モデルと設定ファイルの保持を確認する。Android の自動回転をオンにして起動し、移動中の回転、指を離した後の停止、視点と位置の維持、Licenses を開いたままの回転、ホームに出て向きを変えてからの復帰を確認する。

- Godot の SCREEN_SENSOR は Android で FULL_USER。回転ロックを尊重する。safe_frame.gd が Android のウィンドウの安全領域を論理座標に変換する。HUD とライセンス表示を共通の枠に入れ、ドラッグ・ピンチも同じ座標系に変換。サイズ変更、フォーカス喪失、中断・復帰時は指の割当を解除する。縦ではカメラの追従距離を 1.2 倍にし、ユーザーのズーム設定と向きは維持する。
- `scripts/check.sh` で 5 種類の縦横比、非対称な切り欠き相当の余白、スティック・ダッシュ・ピンチの同時入力と解除、ライセンス操作を確認。ヘッドレスでは 64×64 のダミーウィンドウに合わせ、操作枠の寸法をテスト内で変更する。実際の描画確認には次のコマンドを使う。
- `scripts/rotate.py` は CI 専用 APK で adb から Android の向きを変更し、描画フレームごとの状態とタッチ座標を読み取る。縦横のコールドスタート、移動中の往復、HOME から同じプロセスに復帰、保存ファイルの保持を検証。スクリーンショットはランナーの一時領域だけで確認し、APK・鍵・画像をアップロードしない。ARM64 の実機、実際のノッチとセンサーは別途確認が必要。

```bash
xvfb-run -a -s "-screen 0 1600x1280x24" godot --audio-driver Dummy --fixed-fps 60 --script tests/rotation.gd
```

## Phase 6 固定主人公と画質

上記の MPFB2 成人ターゲットから手を抽出し、Blender 4.3.2 の細分化面から法線を転写。軽量版は面を削減し、手首と肘のウェイトを補間する。元ファイルのハッシュを確認する再生成コマンドは `blender -b --factory-startup --python-exit-code 1 -P scripts/sculpt.py -- /path/to/assets`。出力は avatar/hand.tres。上衣は同じ CC0 素材の衣服用の面（helper-tights）を使う。肩から袖までを一続きの生地として切り出し、腕の角度、布のゆとりと折り目を調整。上記コマンドの scripts/sculpt.py を scripts/tailor.py に変更して avatar/haori.tres を再生成できる。襟・帯・袴・髪は独自に生成。17 骨の歩行・跳躍リグを維持。顔の表情と髪の光沢は近景向け。手指個別の動き、布の物理シミュレーション、全身の外部リグは含まない。

右上の Detail で切替。Low（Android 起動時）は 3D 解像度を 63% にし、影は 16 m の単一投影、樹木は 20 m から遠景版に変更。花畑を残し、草の描画密度を約 1/4 にする。High は等倍、影は 40 m（2048 角の単一投影）、樹木は 36 m から遠景版。UI と物理判定は共通。PC の定点計測コマンドの末尾に `-- --eco` を付けると Low で起動する。


初期のカメラ距離は横 4.55 m、縦 5.46 m。tests/rig.gd は平坦な広場で歩行と走行を各 60 フレーム、60 Hz で検査する。各区間の先頭 18 フレームを除き、足裏の高さが 15 mm 以内、傾きが小さい連続接地フレームの進行方向のずれを測る。斜面・急旋回中の完全な足の固定は未検証。旧設定ファイルを含むユーザーデータの削除処理はない。


## 0.10 描画の比較

`xvfb-run -a godot --audio-driver Dummy --disable-vsync --fixed-fps 60 --script tests/views.gd -- --eco`。High は末尾の --eco を --high に変更。シミュレーションの刻みを固定し、描画後の実経過時間を集計する。Xvfb は同期制御をサポートしない場合がある。実機のフレーム時間は Stats を使う。地形の衝突は従来の 2 m 格子のまま。描画は 16 区画に分け、家の足元に頂点色で陰影を付ける。海は 4 m 格子。樹冠の葉の重なりを減らし、太陽の影の範囲を制限。肌とまぶたは元の頭部と独自のシェーダーで描画。追加の外部素材なし。

## 0.11 主人公の形状確認

同じ CC0 原型の顔と首、手、衣服用メッシュを使用。覆われる肌の面は追加していない。眼窩とあごの立体形状、襟の折り込み、肩から袖の張りを再生成した。簡略化の際は Blender の頂点属性で袖と胴の所属を引き継ぐ。袖口と袴は内側に戻る断面で厚みを作り、手指、髪、足の甲も調整。衣服の変形は共有リグに依存するため、極端な姿勢では袖と腕当て、髪と鞘の重なりを確認する。

上記の character_views.gd は quarter.png を含む実行画面を保存。インポート後に以下で近景の確認用モデルを取り出せる。ゲーム同様の17骨と4動作を含む。GLB は頂点色近似で、まばたき・髪の光沢・布の織りは Godot 実行時のみ。build 以下の出力はバージョン管理と APK の対象外。

```bash
mkdir -p build
godot --headless --script tests/model_export.gd
# build/Traveler.glb
```

## 0.12 表情と毛流れ

CC0 原型は上記のまま。写真・外部の肌や髪のテクスチャは使用していない。自作の `scripts/complexion.py` をルートで `python scripts/complexion.py` として実行すると、固定シードから 512×512 のマップを3枚生成する（NumPy 2.3.5 / Pillow 13.0.0 で確認）。通常のビルドでは再生成不要。

- complexion は顔前面の UV 上に赤み・目元と鼻の陰影・粗さを格納。relief は法線用の微細勾配と明度のばらつき。fiber は毛の濃淡・傾き・変化量。全て線形データでミップマップを生成。
- 眼球前面と上下まぶたの各格子は頭の骨に追従する。UV の範囲で顔、眉、角膜、まぶたを識別。閉眼時は上下の縁を移動し、視線、眉、口角を小さくずらす。GLB は正面の虹彩を頂点色で近似し、シェーダーの動きは含まない。
- 髪は不透明な扁平断面と細い束を併用。近景の接線から光沢方向を求め、遠景で細い束と専用の髪シェーダーを省略する。表情と髪の質感はゲーム内で確認する。

```bash
mkdir -p build
xvfb-run -a godot --audio-driver Dummy --fixed-fps 60 --script tests/face_views.gd
xvfb-run -a godot --audio-driver Dummy --fixed-fps 30 --script tests/expression_reel.gd
```

build/face-*.png に正面・斜め・側面・後頭部・閉眼・目元を、build/expression に7秒分の無音連番を保存する。撮影用の画角はゲーム操作時のズーム範囲を超える。通常距離は character_views.gd の travel.png を参照。

通常の追従距離では目の高さが数ピクセル以下になるため、顔も頂点色と固定した虹彩を使い、肌マップと表情の更新を省略。近づくと最新の時刻で再開する。

## 0.14 海辺・操作感と初期化

- 桟橋の足元の陰、波打ち際、沖の風紋を分けて描画。遠くの岬は海面下まで伸びる自作の背景で、移動範囲は従来通り。島・道の配置と衝突用グリッドは維持。
- 道の距離計算を16 m区画で絞り込み、地形は高さ配列から法線と衝突面を直接作る。水面下0.5 mより深い四隅のセルだけ地表の描画を省く。tests/routes.gd で総当たりと距離を照合する。
- スティックは中心の遊びから連続的に加速。視点操作の開始時は微細な指ぶれを吸収。着地の約0.12秒前からジャンプを1回だけ受け付ける。中断・回転・広場復帰で保留入力も解除する。
- 比較撮影は tests/views.gd の固定視点で --disable-vsync --fixed-fps 60 を指定し、Low は末尾に -- --eco を付加。固定値はシミュレーション用。描画時間は出力の10フレーム実測値を10で割る。端末は上記手順で別に測定する。
- 海の細波と白波は視点から94 mまでに減衰し、その先では風紋だけを1回サンプル。岬は海面に交差する三角形を残して、水面より完全に下にある区間を描画しない。影の有効距離と画面解像度は維持し、High も単一投影で重複描画を削減。影の輪郭と細い葉の見え方は分割時と異なる。

## 0.15 Android 復帰と Low

- Android では休止通知で描画を止め、上限を一時的に15 fpsにして非表示時の空回りを避ける。復帰通知またはシーン終了で以前の設定を復元。Godot 4.8 の GodotRenderer は次の step() の前に復帰を通知する。既に実行中の EGL のバッファ交換や Android の Surface 自体は GDScript で制御できない。
- API 35 のテストでは同一プロセスで HOME 中の回転3回、同じ向きですぐ戻る操作1回を行う。毎回、復帰通知に加えて新しいフレーム2枚、位置、視点、入力解除を確認。失敗時には自動再起動しない。実機では分割画面、短い通知割り込み、スリープ復帰も要確認。
- Low は影の範囲16 mと3D解像度63%を保ち、影のテクスチャを512角にする。High は2048角。遠景の樹木は同種の9区画分をまとめ、近景側の区画中心からの距離で切り替える。地形は最終色に寄与しない砂や草の計算を省き、カメラ操作だけのときはスティックを描き直さない。

### 復帰試験の判定

Godot 4.8 の [GodotGLRenderView](https://github.com/godotengine/godot/blob/4.8-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/GodotGLRenderView.java) では pause / resume が描画スレッドにキューイングされ、停止・開始は別に扱われる。[GodotRenderer](https://github.com/godotengine/godot/blob/4.8-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/gl/GodotRenderer.java) の復帰通知は onDrawFrame 内で step より前に届く。[GLSurfaceView](https://github.com/godotengine/godot/blob/4.8-stable/platform/android/java/lib/src/main/java/org/godotengine/godot/gl/GLSurfaceView.java) では eglSwapBuffers の EGL_BAD_SURFACE により次の描画を待つ場合がある。Activity の OnResume 単独では復帰と判定できない。

- 機内モードで起動後、視点を変え広場から移動。横画面で HOME に戻り、縦に回転して復帰。位置・視点が保たれ勝手に進まないこと、次のスワイプと移動に応答することを確認。移動中に横へ回転してから同じ操作を計3回行う。
- 横のまま HOME 直後にアプリへ戻り、Jump に反応するか確認。失敗時は再起動前に時刻、向き、操作と画面の状態を記録。アプリを開き直しても同じ試行の成功とは扱わない。CI の2回目のコールド起動は全復帰試験を通過した後の別試験。
- テスト用 AVD は swangle のソフトウェア描画。実機の性能・OSによるプロセス終了後の状態保持は保証しない。
