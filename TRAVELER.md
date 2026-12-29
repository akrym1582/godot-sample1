# 0.16　旅人のゲーム用データ

原本はこのプロジェクトの [art/Traveler.blend](art/Traveler.blend)（#26、95cd496、SHA-256 94012349f9024c65c4bba6eabef125ef7655cdea2e352f288189677461c94728）。[制作記録](art/NEXT.md) と [軽量化記録](art/LITE.md) を参照。#27 の編集版も高密度版もビルドには不要。

プロジェクト所有者の依頼により、その提供モデルを本作に組み込む。第三者向けライセンスの明記は確認できず、別用途での再利用許諾は保証しない。旧主人公の MPFB2 の CC0 表記は適用しない。原本内の brocade.png（SHA-256 27463b632aaac48bc7e7ddf274eaaf5c37873e2e3cb7e8dee43d42584be52aa0）、brocade_n.png（3e59549da55c2f0457088174b784943dc96416e24c276730385dd59c34aeabd2）は個別の制作元やライセンスを確認できず、GLB と APK には複製していない。参照画像、外部素材、音楽は追加していない。

## 再生成

Blender 4.3.2 と Godot 4.8 stable。ルートから実行。原本は保存せず、ゲーム用 GLB 2 個だけを上書きする。CI は同梱の GLB を直接インポートする。

```bash
blender -b --factory-startup -Y --python-exit-code 1 -P scripts/traveler_glb.py
godot --headless --import
scripts/check.sh
LP_NUM_THREADS=4 xvfb-run -a godot --audio-driver Dummy --disable-vsync --fixed-fps 60 --resolution 960x540 --script tests/benchmark.gd
```

- 立位 1 の表示対象73部品。スタジオ、別装備、撮影用アニメーションは除外。カメラ距離に応じて Traveler.glb と TravelFar.glb を切り替える。各4面群で髪は不透明な立体束。頂点色と粗さを使用。原本の Eye plane 上に虹彩・反射光を再構成し、1557の閉眼から頭部移動を取り除いてまばたき1種を抽出。Cycles の織柄、光沢、法線の細部は完全には再現しない。
- 51骨の階層と立位の関節中心を維持し、局所軸をゲーム軸に揃える。原本の全装備で5骨の影響を受ける袖316頂点は上位4本に正規化。袴の前面は左右の大腿に合わせて追従を強めた。アニメーションは実移動距離を位相にした手続き型。原本にある蹴り・抜刀等の映像用タイムラインはゲームに使用しない。
- tests/rig.gd で実際の入力、スキン、着地、接地中の足の移動量を検査。tests/face_views.gd、tests/character_views.gd、tests/rotation.gd、tests/reel.gd は描画できる環境で実行。ベンチは各画角で16回待機、40描画の中央値・p95（ms）、描画回数、プリミティブ、静的メモリ（バイト）。固定ステップは実測fpsではない。
