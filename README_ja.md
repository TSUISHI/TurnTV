# TurnTV と TurnTVPlayer

[English](README.md) | 日本語

**TurnTVPlayer** は、手元の動画を4:3のブラウン管テレビ風に再生するWindows用動画プレーヤーです。動画をドロップし、映像をダブルクリックすると、ウィンドウ枠のない全画面で楽しめます。再生しながら、走査線の強さや色にじみ、テレビの枠（ベゼル）に映り込む光の濃さを調整できます。

**TurnTV** は、同じNTSC信号とブラウン管の効果をデスクトップの一部にかける画面キャプチャツールです。ドット絵を描きながら、ブラウン管に映したときの見え方を確認するために作りました。

## ダウンロード（Windows x64）

| アプリ | 用途 | ダウンロード |
|---|---|---|
| **TurnTVPlayer** | 動画ファイルを再生 | [TurnTVPlayer v0.1.2（ZIP）](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.2/turnTVPlayer-Windows-x64.zip) |
| **TurnTV** | デスクトップの一部をリアルタイム表示 | [TurnTV v1.0.1（EXE）](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.1/TurnTV_v1.0.1.exe) |

[TurnTVPlayerのリリース情報とSHA-256](https://github.com/TSUISHI/TurnTV/releases/tag/player-v0.1.2) ・ [TurnTVのリリース情報](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.1)

**TurnTVPlayer v0.1.2 ZIP — SHA-256**

```text
A68D991D9B6C367D0DEC25E4800F164B4B9D2D533EF11835C7BB880CE9EDA26D
```

## TurnTVPlayer

![TurnTVPlayerで4:3の動画を再生した例。ブラウン管の走査線とベゼルへの映り込み](docs/images/turnTVPlayersample.png)

### Windowsで動画を再生する

1. [TurnTVPlayerのZIPファイル](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.2/turnTVPlayer-Windows-x64.zip)をダウンロードします。
2. ZIPをフォルダーごと展開します。`turnTVPlayer.exe`、`turntv_decoder.exe`、`turntv.dll` は同じフォルダーに置いてください。配布版にはデコーダーが付属し、Pythonのインストールは不要です。
3. `turnTVPlayer.exe` を起動して動画をドロップするか、**Ctrl+O** でファイルを開きます。起動中にエクスプローラーから別の動画を開くと、同じウィンドウで再生します。

MP4、MKV、AVI、MOV、WebM、MPEGなど、付属のFFmpegが対応する形式を再生できます。映像と音声はそれぞれ最初のトラックを使用します。

### 映像の見え方

- **4:3の画面に合わせる**　映像の中央を4:3に切り出し、560 × 420画素で表示します。16:9の動画では左右をそれぞれ12.5%ずつカットします。DVDやDVなど、画素が正方形でない映像でも元の縦横比を考慮します。
- **インターレースの動きを残す**　奇数・偶数ラインを縮小前に分離し、210ラインずつ交互に更新します。毎秒29.97フレームの映像なら毎秒59.94フィールドで再生します。直前のフィールドは初期設定で72%の明るさで残ります。「前フィールドの明るさ」で0～100%に調整できます。
- **全ラインを毎回表示する**　プログレッシブ動画は420ラインすべてを使います。インターレース動画でも「インターレース解除」をオンにすると、FFmpegのBWDIFで各フィールドの欠けたラインを補間します。フィールド順は自動判定のほか、上先行（TFF）・下先行（BFF）も選べます。

すべてのフィールドを個別に表示するには、動画のフィールドレートに見合うディスプレイのリフレッシュレートと描画性能が必要です。表示が間に合わず省略したフィールド数は、画面下部に表示されます。

### 再生中の操作

| 操作 | 動作 |
|---|---|
| 映像をクリック / Space | 再生・一時停止 |
| 映像をダブルクリック | 枠なし全画面と通常表示を切り替え |
| 映像上でマウスを動かす | シークバーを表示。クリックやドラッグで再生位置を変更 |
| 右クリック | 「映像調整」を開閉 |
| ↑ / ↓ | 音量を3%ずつ増減 |
| M | 消音・解除 |
| ← / → | 15秒戻る・進む |
| Ctrl ＋ ← / → | 60秒戻る・進む |
| Shift ＋ ← / → | 180秒戻る・進む |
| Ctrl ＋ Shift ＋ ← / → | 600秒戻る・進む |
| F11 | 操作ボタンを残した全画面表示を切り替え |
| Esc | 全画面を解除・映像調整を閉じる |

全画面でマウスを動かすと、画面下部に操作バーが現れます。再生・一時停止、前後15秒の移動、消音、音量調整、全画面の解除をマウスで操作できます。

マウスが止まると約0.3秒でバーとカーソルが一緒に消えます。バーにマウスを乗せている間やドラッグ中は、どちらも表示したままです。「映像調整」を開いている間もカーソルは消えません。操作名は映像の左上に約0.25秒間表示されます。

### 好みの画質を保存する

右クリックで「映像調整」を開き、「CRT Studio」「Famicom RF」「軽量」を試してみてください。色にじみ、蛍光体マスク、明るい部分の光の広がり、ベゼルへの映り込みなどを調整できます。

好みの画質になったら、パネルの一番下にある **「プリセットへ保存」** を押します。他のプリセットを試した後も、プリセット列の右端にある **「ユーザー」** で保存した状態に戻せます。

終了時のフィールド順、ウィンドウの位置とサイズは次回起動時に復元します。設定の詳細、ビルド方法、テスト手順は [TurnTVPlayerの使い方](player/README.md) をご覧ください。

### ソースから起動する

Godot 4.6以降とPython 3.11以降にパスを通し、リポジトリのルートで実行します。Windows x64版では、C++拡張が別スレッドで映像を受信し、画像を作成します。

```powershell
python -m pip install -r player/backend/requirements.txt
godot --path . player/player.tscn
```

C++拡張を再ビルドする場合は、GitとVisual StudioのC++ビルドツールを用意し、`python -m pip install scons`、`python player/tools/build_windows.py --native-only` の順に実行してください。

## TurnTV

### デスクトップの一部をブラウン管風に表示する

[TurnTV v1.0.1（Windows x64）](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.1) から `TurnTV_v1.0.1.exe` をダウンロードして起動します。このファイルは画面キャプチャ用の単体実行ファイルです。ソースから起動する場合は `godot --path .` を実行します。

画面が暗くなったら、映したい範囲をドラッグして囲みます。選んだ範囲が別ウィンドウに表示され、元の画面の変化がリアルタイムで反映されます。

| 操作 | 動作 |
|---|---|
| 左クリック | キャプチャ範囲を選び直す |
| 左ドラッグ | 映す場所を移動 |
| 中ボタンドラッグ | ウィンドウを移動 |
| ウィンドウの外周をドラッグ | ウィンドウのサイズを変更 |
| マウスホイール | 表示を拡大・縮小 |
| 右クリック | 設定パネルを開閉 |
| 右上の ✕ / Esc | 設定を保存して終了 |

TurnTVではベゼル表示の初期設定はオフです。「アプリ設定」→「ベゼル表示（映り込み）」で切り替えられます。画面キャプチャの詳細は [日本語仕様書](SPEC_Turn_ja.md)（[English](SPEC_TurnTV.md)）をご覧ください。

<details>
<summary>PowerShellで TurnTV_v1.0.1.exe のハッシュを確認する</summary>

```powershell
Get-FileHash TurnTV_v1.0.1.exe -Algorithm SHA256
```

画面キャプチャ版の実行ファイルに対応するSHA-256は次の値です。

```text
0BA89F0CDB4E17855182D456A1113EDCF2DBE987A16214A767CB7CCA220B66DE
```

</details>

## ブラウン管の表現と描画負荷

両アプリはGodot 4.6のGL Compatibilityレンダラーを使用します。第1段のシェーダーでNTSCコンポジット信号の特性を再現し、第2段でウィンドウの表示解像度に合わせてブラウン管の映像を描きます。ベゼルには処理後の映像を上下左右に反射させ、外側ほどぼかしながら暗くします。

高解像度で動作が重いときは「軽量」プリセットを試してください。個別に調整する場合は、ハレーション強度、RGBの横・縦ずれ、水平シャープネスを順に下げるか、ウィンドウを小さくすると描画負荷を抑えられます。TurnTVではキャプチャ間隔を長くするとCPU負荷も下げられます。

2段構成のシェーダーとベゼルは製作中の自作ゲームから移植しました。プリセットや光学効果は [ShaderGlass](https://github.com/mausimus/ShaderGlass) を、同期の揺れ、離調、カラーバーストの変動、RFノイズの表現は [famicom-rf-hackrf-decoder](https://github.com/GOROman/famicom-rf-hackrf-decoder) を参考に、Godot向けに独自に実装しています。
