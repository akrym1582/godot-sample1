# MPFBを使ったTravelerの採寸素体

既存衣装に合わせた採寸素体の別案。MPFBの成人女性の体表を、胴・肩・腰・脚・足のメッシュとして採用した。骨盤から腿、首から鎖骨と上腕までは参照の連続した面を使う。Travelerの91ボーンの関節を目印に位置と向きを合わせ、前腕と首の切り口で既存素体の頭と手を縫合した。新しい面のウェイトを既存の採寸面から移し、腕を上げる際の補正は脇の周囲に限った。

閉面は10,972頂点・16,038面。頭と手には既存の4,678頂点を同じ位置とウェイトで使用。靴なしの身長は172.85 cm。元のゲームモデル、顔、髪、衣装とボーンはBlenderのゲーム制作レイヤーで参照できる。ファイルは採寸素体だけを表示する `Fitting review` ビューレイヤーを開く。近遠GLB、Actions GLB、Tailored D JSONは再生成すると0.36の書き出しとバイト単位で一致した。

## 素材の出所

[MakeHuman Community MPFB v2.0.18](https://github.com/makehumancommunity/mpfb2/tree/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e) のアセットを使用。OBJヘッダーにはData Collection AB、Joel Palmius、Jonas Hauquier、MakeHuman contributorsのクレジットがある。成人女性のマクロターゲットは原型の体表へ適用した。制作にはローカルのメッシュデータのみを使う。ライセンスは [CC0 1.0](https://github.com/makehumancommunity/mpfb2/blob/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/LICENSE.ASSETS.md)。

| 入力 | SHA-256 |
| --- | --- |
| [base.obj](https://raw.githubusercontent.com/makehumancommunity/mpfb2/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/src/mpfb/data/3dobjs/base.obj) | `8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c` |
| [asian-female-young.target.gz](https://raw.githubusercontent.com/makehumancommunity/mpfb2/d0a32e57a7f915cb2f2b95410e2117648c7bbb7e/src/mpfb/data/targets/macrodetails/asian-female-young.target.gz) | `ee17da733288434e5b6fa120497f1fa6e72bf7faad5d694b0431d7275139170d` |

## 採寸と既存衣装

採寸は両案に同じテープの取り方を使用。輪切りの断面を包む外周を測った。胸は腕を体から離したポーズで胴のウェイトを持つ断面だけを囲み、腕を一周に含めない。裄は腕を横へ出して約45°下げ、肩経由で採った。

| 身体の寸法 | 前回の採寸案 | MPFB案 | 差 |
| --- | ---: | ---: | ---: |
| 胸郭周り | 65.6 cm | 84.7 cm | +19.1 cm |
| 腰周り | 45.1 cm | 65.4 cm | +20.4 cm |
| ヒップ周り | 83.6 cm | 95.9 cm | +12.3 cm |
| 裄 左 / 右 | 65.8 / 65.2 cm | 66.6 / 66.3 cm | +0.8 / +1.1 cm |
| 背側の首付け根から床 | 145.4 cm | 145.4 cm | 約0 cm |

胸は最大断面の前後厚が約7.3 cm、横幅が約3.0 cm増えた。腰は前後厚が約8.5 cm、ヒップは横幅が約3.6 cm増えた。旧案と同じ着用ゆとりを確保する場合、上表の身体周長の増分が仕上がり寸法を見直す出発点になる。身頃の前後に増分を配分し、肩と背面の袖付けを試着で確認する。帯の内周と、袴の上部・腰から腿へ移る断面も別に調整する。裄と身丈の差は小さいので、周長の増分を丈に割り振る必要はない。反物の裁断幅、重ね分、縫い代はゆとりと分けて決める。

同じカメラで立位、歩行、腕上げ、しゃがみを比較した。丸みのついた肩から上腕、骨盤から腿の面が前案より連続している。腕上げには脇の折れが残る。近景の試着では上衣の胸・肩・背面と、帯より下の袴に食い込みが見える。

実際の近遠のゲームリプレイから、従来の当たり判定で動いた布面とボーンを採取し、2種類の採寸素体を比較した。数値は交差三角形ペアで、貫通深度は含まない。人体を布の当たり判定に使った場合の動きは別試験になる。

| 近景の位相 | 上衣 前回 → 新案 | 袴 前回 → 新案 |
| --- | ---: | ---: |
| 立位 | 3,172 → 6,427 | 0 → 860 |
| 歩行 | 2,979 → 6,426 | 29 → 758 |
| 反転 | 3,449 → 6,515 | 279 → 812 |
| 跳躍 | 3,864 → 6,944 | 311 → 796 |

遠景でも同じ方向の差が出た。現在のモデルは採寸・試着用として保存した。

## 再生成

```sh
blender -b /tmp/Traveler-Hand-Fit.blend --disable-autoexec --python-exit-code 1 \
  -P tools/single_humanoid/build_mpfb_fitting.py -- \
  /tmp/base.obj /tmp/asian-female-young.target.gz /tmp/Traveler-MPFB-Fitting.blend

xvfb-run -a blender -b /tmp/Traveler-MPFB-Fitting.blend --disable-autoexec --python-exit-code 1 \
  -P tools/single_humanoid/review_mpfb_fitting.py -- \
  /tmp/Traveler-Adult-Form.blend /tmp/base.obj /tmp/asian-female-young.target.gz \
  /tmp/mpfb-review --motion-to /tmp/mpfb-walk
```

ゲームから採取した布面と比較する場合は [前回の採寸手順](traveler-master.md#wafuku-measurement-and-garment-screen) のリプレイを使い、レビューの引数へ `--replay /tmp/wafuku-poses --measure-only` を追加する。Blenderの保存ファイルは採寸用の編集原本として扱う。
