# turnTVPlayer

TurnTVのNTSC/RF・CRT表現と映り込み付きベゼルを継承した動画プレーヤーです。
TurnTVリポジトリ内の別アプリとして追加しています。TurnTV本体は従来の画面キャプチャ用です。

## 表示仕様

- 内部映像は **560×420、4:3固定**。420は色形式の「4:2:0」や480の意味ではなく、縦420画素です。
- 16:9動画は左右を各12.5%切り、中央の4:3だけを表示します。横につぶしません。
- DVD/DVなどの非正方形ピクセルも、サンプルアスペクト比を考慮して切り出します。
- プログレッシブ動画は420p。インターレース動画は **420ラインのラスターに210ラインずつ**、元動画のPTS順で交互に表示します（420i）。
- 標準ではフィールドを分離してから縮小します。「映像調整」→「インターレース解除」をオンにすると、FFmpegのBWDIFで各フィールドの欠けたラインを補間し、59.94フィールド/秒なら59.94fpsの420pで表示します。プログレッシブ動画はそのままです。解除設定は終了時に保存されます。
- 29.97フレーム/秒のインターレース動画なら59.94フィールド/秒、25なら50フィールド/秒。再生を止めると映像・フィールド・音声も止まります。
- フィールド順は自動検出。誤ったメタデータの動画ではTFF／BFFを手動指定できます。
- 音声がある場合は、音声出力で消費したサンプル数を再生時計に使用します。シークでは音声・映像のバッファを破棄し、指定時刻前のデータを捨てます。
- 表示ウィンドウは4:3を保って拡大縮小します。フィールド表示は通常の液晶上のラスター再現であり、HDMI信号自体をインターレース方式へ切り替える機能ではありません。
- 全フィールドを別々に見せるには、ディスプレイのリフレッシュレートと描画性能がフィールドレートを満たす必要があります。不足や表示遅延による省略は画面に表示します。

## ユーザープリセット

「映像調整」の一番下で「プリセットへ保存」を押すと、映像の調整値、ベゼル表示、映り込みの不透明度、インターレース解除を1件保存します。プリセット列の右端にある「ユーザー」で呼び出せます。初回保存までは「ユーザー」は無効です。

他のプリセットへの切り替え、既定値へのリセット、アプリの終了では上書きされません。音量、最前面、画面全体表示は呼び出し時の状態を維持します。

## 画面全体表示

「映像調整」または右クリックで「画面全体表示」にチェックを入れると、ウィンドウ枠と上下の操作バーが消えます。4:3の比率とベゼル設定を維持し、モニター全体を使って表示します。右クリックで設定を再表示できます。EscまたはF11で直前の表示に戻ります。通常の「全画面」ボタンは操作バーを残します。

## 再生機能

動画を開く／ドラッグ＆ドロップ、再生・一時停止、停止、シークバー、前後移動、音量、消音、全画面、リピートを備えます。
MP4、MKV、AVI、MOV、WebM、MPEG/TS/VOBなど、同梱PyAV/FFmpegのデコーダーが対応するローカル動画を再生します。最初の動画・音声トラックを使用します。DRM動画、字幕表示、プレイリスト、ストリーミングURLはこの版の対象外です。

「映像調整」または右クリックから、TurnTVの信号劣化・色にじみ・RFノイズ・走査線・蛍光体マスク・ガンマ・画面カーブ・コンバージェンス・ハレーションを調整できます。
CRT Studio／Famicom RF／軽量プリセット、最前面設定、ベゼル表示のオン・オフも継承しています。
ベゼル画像はプレーヤーのシーンに埋め込み済みで、外部PNGは不要です。初回と旧設定からの移行時は表示をオンにします。
「映像調整」→「映り込みの不透明度」で0（反射なし）〜1（最大）に調整できます。初期値は0.75で、終了時に表示設定と一緒に保存します。
既存の「480i風」スイッチは表示せず、動画本来のフィールドを使用します。解除がオフならCRT効果を0にしても実フィールドの交互表示は維持します。
起動時は前回の通常ウィンドウの位置とサイズを復元します。全画面で終了した場合は切り替え前の位置に戻り、モニターを外してタイトルバーが画面外になる場合はメイン画面に戻ります。
設定はTurnTV用とは別の`turntvplayer_settings.json`へ終了時に保存します。

| 操作 | 動作 |
|---|---|
| Ctrl+O / 開く | 動画ファイルを開く |
| 映像を左クリック | 再生・一時停止（ダブルクリックの判定後） |
| 映像を左ダブルクリック | 枠・操作バーのない画面全体表示と通常表示を切り替え。再生状態は維持 |
| Space | 再生・一時停止 |
| ← / → | 前後5秒 |
| −10秒 / +10秒 | 前後10秒 |
| M | 消音・解除 |
| F11 | 全画面・解除 |
| Esc | 全画面解除／映像調整を閉じる |
| 右クリック | 映像調整を開閉 |

## ソースから起動

Godot 4.6以降、Python 3.11以降（推奨3.12）を用意し、リポジトリのルートで実行します。

```powershell
python -m pip install -r player/backend/requirements.txt scons
# Windows x64、GitとVisual StudioのC++ビルドツールが必要
python player/tools/build_windows.py --native-only
godot --path . player/player.tscn
# ファイルを指定して開く場合
godot --path . player/player.tscn -- "C:\Movies\動画.mp4"
```

Windows x64版はC++拡張が別スレッドで映像を受信し、RGB画像を作成します。初回ビルド時にgodot-cpp 10.0.1を取得します。拡張がない環境ではGDScript版に切り替わります。
Windowsでは`player/run-player.cmd`も使用できます。GodotがPATHにない場合は環境変数`GODOT`へ実行ファイルのパスを設定してください。PythonがPATHにない場合は`TURNTVPLAYER_PYTHON`へPython実行ファイルのパスを設定します。

## Windows版のビルド

GitHub Actionsの **Build turnTVPlayer for Windows** を実行すると、`turnTVPlayer-Windows-x64`アーティファクトを作成します。
ローカルビルドはWindows上で、Godot 4.6と同じ版のエクスポートテンプレートをインストールしてから実行します。

```powershell
python -m pip install -r player/backend/requirements.txt pyinstaller scons
python player/tools/build_windows.py --godot "C:\Tools\Godot_v4.6-stable_win64.exe"
```

出力先は`dist/turnTVPlayer/`です。`turnTVPlayer.exe`、`turntv_decoder.exe`、`turntv.dll`を含むフォルダーごと配布してください。同梱デコーダーがある配布版では、利用者のPCへのPythonインストールは不要です。ライセンス文書も同じフォルダーで配布してください。

## 検証

```powershell
python -m unittest discover -s player/tests -v
```

FFmpeg CLIがある場合、テストは人工のTFF/BFF動画を作成し、実際のフィールド分離・順序・50fields/sの時刻・シーク・PCMを検証します。FFmpeg CLIがなければそのテストのみスキップします。
Godot側の通しテスト（約2秒のインターレース・音声付き動画を指定）:

```powershell
godot --headless --path . --script player/tests/playback_smoke.gd -- "C:\Tests\interlaced.mpg"
```

デコード処理は`player/backend/decoder.py`、再生制御は`player/player.gd`、実フィールド表示は`player/player_display.gdshader`です。元のNTSC・CRTシェーダーおよびベゼルはTurnTVと共有しています。

参考: [FFmpeg separatefields](https://ffmpeg.org/ffmpeg-filters.html#separatefields)、[Godotコマンドライン](https://docs.godotengine.org/en/4.6/tutorials/editor/command_line_tutorial.html)。
