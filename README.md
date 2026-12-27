# IslandLife • Android 試作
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

頭・首と手に CC0 素材を利用（下記台帳）。外部音楽なし。Godot および同梱ライブラリの表記は [Godot License](https://godotengine.org/license/) を参照。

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

頭部と首を除き本作で制作。外部音楽、購入素材なし。第三者向けの独自素材の再利用許諾は別途定める。

| 対象 | 生成元 |
|---|---|
| 海岸、道、地形、水面、空 | terrain.gd、coast・tide・sky の gdshader、Godot 組込み FastNoiseLite |
| 住居、庭、ベンチ、灯具、桟橋、展望台 | craft.gd、village.gd、island.gd |
| 植物、樹冠、岩 | flora.gd と landscape.gdshader |
| 冒険者、操作 UI、アイコン | avatar の各スクリプト、main.gd、art.gd、controls.gd、icon.svg |

俯瞰確認は `xvfb-run -a godot --audio-driver Dummy --script tests/overview.gd`。撮影用の平行投影カメラで霧と HUD を非表示にし、遠景の樹木と草花を全域に表示する。通常の歩行画面は tests/views.gd を使用する。

展望台は板 28 枚を覆う連続した床で支え、進入路からの段差は 1.8 cm。ルート試験では坂から北側の手すりまで進んで戻る。桟橋と Aster の玄関も往復し、各物理フレームの接地、床面からの足元の高さと急な落下を検査する。tests/views.gd は手すりの手前も撮影する。

## Phase 3 冒険者

髪を含めて約 1.80 m。生成りの羽織、朱の帯、藍の袴、花の髪飾りを着けた旅人。背負った刀は装飾用。Phase 3 の原型と動作を本作で作成。島と衝突カプセルは従来通り。Phase 4 で顔と着せ替えを更新。

- avatar/traveler.gd の Skeleton3D に 17 本の骨（結い髪と羽織の裾を含む）。loft.gd が断面から生成したメッシュを共通 Skin に割り当て、髪飾りは HeadSocket に固定。portrait.gd は顔・髪・髪飾り、outfit.gd は身体・服・羽織の裾と鞘・ボトムス・靴を生成。カメラアーム長 4.3 m 超で簡略化し 3.9 m 未満で戻す。
- motion.gd が生成する 4 クリップを AnimationTree で補間。実移動速度に応じて再生速度を調整し、接地面から足首を補正する。段差をまたぐ左右独立の接地判定や布の物理計算はなく、急な段差や屈伸でずれや衣服の干渉が残り得る。
- scripts/check.sh の tests/rig.gd でボーン、ウェイト、遠近切替、歩行・走行・ジャンプ・着地、足裏とカプセルを確認。描画確認は下記。接写は確認用の画角。動画用連番は固定タイムステップで実行するため性能測定には使わない。
- AVD のソフトウェア描画は前段階の起動直後に 2 fps で大幅な改善が必要。実機測定は未実施。Phase 6 で影、葉の透過、地形、遠景、描画解像度と画質設定を比較予定。

```bash
xvfb-run -a godot --audio-driver Dummy --fixed-fps 60 --script tests/character_views.gd
xvfb-run -a godot --audio-driver Dummy --fixed-fps 30 --script tests/reel.gd
```

## Phase 4 着せ替え（開発時のみ）

通常プレイでは無効。エディター版のテスト専用引数 `-- --wardrobe-test` を指定して起動し、右上の Wardrobe をタップ。Hair・Jacket・Bottom・Shoes・Pin で形を選択。Hair dye・Skin・Eyes・Fabric が色。Fabric は上着と羽織の生地・甲冑の差し色を変える。左側（縦画面は上）の人物をドラッグして回転、ピンチで顔まで拡大。Reset は試着中の初期化、Cancel は破棄、Apply は確定して探索に戻る。アプリを完全に終了して再起動し反映を確認する。

- wardrobe/catalog.tres に形状 ID と色を格納。ID をサムネイルとメッシュの生成に共用。独立した SubViewport で試着する間は探索を停止し、入力があるときだけプレビューを描画。128 角の微細な模様と法線マップを手続き生成して共用する。眼・眉・まつ毛・髪と装備は自作。
- 保存はアプリ内の user://wardrobe.json のみ。形式 1、最大 2048 バイト。書き込み時は一時ファイルから置換。破損・未知の形式では初期値、不明な ID は項目単位で復旧。外部ストレージと通信は不要。
- scripts/check.sh で保存形式、実際のタッチ経路、スキン、形状差、破棄、保存、別プロセスでの再起動を確認。描画は `xvfb-run -a godot --audio-driver Dummy --fixed-fps 60 --script tests/wardrobe.gd -- --wardrobe-test`。テスト専用ファイルを使用。Phase 4 時点の API 35 CI では起動直後の選択、取消、保存、強制終了、再起動と破損時の復旧を確認。回転を伴う HOME 復帰、ARM64 実機、全組み合わせの布の干渉と実機性能は別途確認が必要。

### 頭部の出典

[MakeHuman Community MPFB2](https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc/src/mpfb/data) の Data Collection AB、Joel Palmius、Jonas Hauquier、MakeHuman contributors による資産を利用。[ライセンス C・D](https://github.com/makehumancommunity/mpfb2/blob/30c159e4632ce72a6c0c6ec9650987cf432608cc/LICENSE.md) と [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) により改変・商用利用・再配布・ソース収録・APK 収録可、必須帰属表示なし。Licenses 画面にも出典を記載。アドオンのプログラムと全身原型は含めない。

| 元データ（上記 data 以下） | SHA-256 |
|---|---|
| 3dobjs/base.obj | 8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c |
| targets/macrodetails/asian-female-young.target.gz | ee17da733288434e5b6fa120497f1fa6e72bf7faad5d694b0431d7275139170d |

頭と首を切り出し、表情・首の寸法を調整。スムーズ法線、肌・頬・唇・まぶたのマスク、近景 8676 面・遠景 1490 面を avatar/head.tres に保存。通常のビルドで元データは不要。再生成する場合は上記 2 ファイルをリポジトリ外の同じディレクトリに置き、NumPy 付き Python で `python scripts/head.py /path/to/assets`。

## Phase 5 固定主人公と画面回転

通常版では高結びの主人公に固定。着せ替えボタンとタッチ領域を無効化し、以前の wardrobe.json は読み書きしない。開発用テストは別ファイルを使用する。Android の自動回転をオンにして起動し、移動中の回転、指を離した後の停止、視点と位置の維持、Licenses を開いたままの回転、ホームに出て向きを変えてからの復帰を確認する。

- Godot の SCREEN_SENSOR は Android で FULL_USER。回転ロックを尊重する。safe_frame.gd が Android のウィンドウの安全領域を論理座標に変換する。HUD とライセンス表示を共通の枠に入れ、ドラッグ・ピンチも同じ座標系に変換。サイズ変更、フォーカス喪失、中断・復帰時は指の割当を解除する。縦ではカメラの追従距離を 1.2 倍にし、ユーザーのズーム設定と向きは維持する。
- `scripts/check.sh` で 5 種類の縦横比、非対称な切り欠き相当の余白、スティック・ダッシュ・ピンチの同時入力と解除、ライセンス操作を確認。ヘッドレスでは 64×64 のダミーウィンドウに合わせ、操作枠の寸法をテスト内で変更する。実際の描画確認には次のコマンドを使う。
- `scripts/rotate.py` は CI 専用 APK で adb から Android の向きを変更し、描画フレームごとの状態とタッチ座標を読み取る。縦横のコールドスタート、移動中の往復、HOME から同じプロセスに復帰、保存ファイルの保持を検証。スクリーンショットはランナーの一時領域だけで確認し、APK・鍵・画像をアップロードしない。ARM64 の実機、実際のノッチとセンサーは別途確認が必要。

```bash
xvfb-run -a -s "-screen 0 1600x1280x24" godot --audio-driver Dummy --fixed-fps 60 --script tests/rotation.gd
```

## Phase 6 固定主人公と画質

上記の MPFB2 成人ターゲットから手を抽出し、Blender 4.3.2 の細分化面から法線を転写。軽量版は面を削減し、手首と肘のウェイトを補間する。元ファイルのハッシュを確認する再生成コマンドは `blender -b --factory-startup --python-exit-code 1 -P scripts/sculpt.py -- /path/to/assets`。出力は avatar/hand.tres。全身を覆う衣装と髪は独自の曲線・断面から生成し、17 骨の歩行・跳躍リグを維持。顔の表情と髪の光沢は近景向け。手指個別の動き、布の物理シミュレーション、全身の外部リグは含まない。

右上の Detail で切替。Low（Android 起動時）は 3D 解像度を 72% にし、影は 18 m の単一投影、樹木は 24 m から遠景版に変更、花畑を残して草の小物を省く。High は等倍、影は 44 m、樹木は 36 m から遠景版。UI と物理判定は共通。PC の定点計測コマンドの末尾に `-- --eco` を付けると Low で起動する。
