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

自作プリミティブのみ。外部素材・音楽なし。Godot および同梱ライブラリの表記は [Godot License](https://godotengine.org/license/) を参照。

## オフラインのライセンス表示

機内モードで起動し、左上の **Licenses** を開く。Godot Engine 4.8-stable (official)、ソースのハッシュ、Godot の著作権・許諾文を確認。上にスワイプすると COMPONENTS AND COPYRIGHTS にファイル、権利者、適用ライセンス、LICENSE TEXTS に各原文が続く。末尾の Zlib までスクロール可能。**Close** でゲームに戻る。

- `scripts/check.sh` は固定版の Engine.get_version_info、get_license_text、get_copyright_info、get_license_info から GodotNotices.txt を生成。ローカルで直接起動しファイルがない場合も同じ API から画面を構成する。
- スモークテストはタップで画面を開き、104 件の構成要素の名称・著作権・適用ライセンスと 19 種類のライセンス原文、バージョン、Godot 本文、スクロールと閉じる操作を確認。エンジン更新時は件数を再確認する。描画実行では build/licenses.png と build/licenses-end.png も保存する。
- `scripts/check.sh apk` は APK の assets/GodotNotices.txt と生成物をバイト比較し、表示スクリプトの収録を確認する。実機での表示確認は別途必要。

## Phase 1 操作確認

試験用の小さな島。左下のスティックで歩き、右側の空き領域でスワイプすると視点が回り、右側の 2 本指でズーム。Dash を押しながら移動すると走り、Jump で跳ぶ。正面の木道で傾斜、斜め前の果樹で衝突を確認。右上の To plaza で広場に戻る。移動中にホームへ移って復帰する、または端末を回転して、指を離した後に動き続けないことを確認する。

- scripts/check.sh は main.tscn 経由でタッチ、複数指の独立、物理挙動、入力の解除とライセンスを検証。Linux の描画は上記 xvfb-run で build/phase1.png に保存。
- 同一リポジトリの PR と main の手動 CI は ARM64 の検査後、別パッケージ org.islandlife.ci の Android CI プリセットを x86_64 専用に出力する。API 35 の KVM AVD と SwiftShader（ANGLE 経由の swangle）で adb のスワイプとタップ、移動・停止、ジャンプ、ホームからの復帰を確認。APK や鍵のアップロードなし。フォークの PR は高速なヘッドレス検証のみ。
- 配布用 org.islandlife.prototype は ARM64 専用。AVD の結果と実機のマルチタッチ・性能・上書き更新は別に検証する。
