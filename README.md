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

build/ に APK、SHA256SUMS、commit.txt、tests.log。APK を ARM64 端末へ直接転送してファイルからインストールする場合は該当アプリのインストール許可を終了後戻す。機内モードで IslandLife を起動。Phase 0 は Change color のタップで赤と青の切替を確認。
Godot 自動生成の試験鍵はリポジトリ外。同じ環境の同じ鍵のみ上書き更新可。別鍵の CI は毎回新規インストール用。削除時は保存データも消える。継続配布前に固定試験鍵を保護された Secrets に設定すること。
PR はテストのみ。既定ブランチの手動実行でのみ APK を一時生成して署名・ABI・SHA-256 を確認。APK、署名鍵のアップロードなし。

自作プリミティブのみ。外部素材・音楽なし。Godot および同梱ライブラリの表記は [Godot License](https://godotengine.org/license/) を参照。
