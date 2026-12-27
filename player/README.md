# TurnTVPlayer v1.3.2

初回はZIPをすべて展開し、同梱の `Updater.exe` を本体と同じフォルダーに置いてください。起動時に新版が見つかり「はい」を選ぶと、SHA-256を照合して `TurnTVPlayer_new.exe` を保存します。`Updater.exe` の起動後に設定と再生状態を保存して終了します。`Updater.exe` は終了を確認し、旧版を `TurnTVPlayer_old.exe` に退避して新版に差し替え、プレーヤーを再起動します。

The Windows build checks GitHub at startup. Choose Yes to verify and install the release in place and restart. In 16:9 mode the full picture is centered with black borders.

**開く → ドライブ一覧 → Network** でPC名、共有フォルダーの順にダブルクリックします。検索中でも `\\PC名\共有名` を入力して「開く」を押せます。Windowsのネットワーク探索で見つからないPCも、共有パスが分かれば直接開けます。

**Open → drive list → Network** lists computers and shared folders. Double-click an entry or enter a path such as `\\server\share` while discovery is running.

**映像調整 → モニター** で「4:3（標準）」と「16:9（地デジ）」を切り替えます。映像上でホイールを上に回すと拡大、下に回すと縮小します（1段1.1倍、10～800%）。画面比率と倍率は次回起動時にも引き継ぎます。

**Picture → Monitor** switches between 4:3 and 16:9. Scroll over the picture to zoom in or out (10–800%). Both settings persist across sessions.

TurnTVのNTSC/RF・CRT表現と映り込み付きベゼルを継承した動画プレーヤーです。
TurnTVリポジトリ内の別アプリとして追加しています。TurnTV本体は従来の画面キャプチャ用です。

Starting with v1.2.2, TurnTVPlayer uses Japanese on systems with Japanese as the display language and English on all other systems. Channel names and file names stay as provided.

TurnTVPlayer v1.2.2以降は、OSの表示言語が日本語なら日本語、それ以外なら英語で表示します。チャンネル名やファイル名は元の表記のままです。

In v1.2.3, open a Windows folder shortcut (`.lnk`) in the file picker to browse its target. File shortcuts take you to the containing folder. The player also supports the extensionless HLS video segments used by NTV NEWS, FNN Prime Online and MBS News in the [Free-TV Japan list](https://github.com/Free-TV/IPTV/blob/master/lists/japan.md).

v1.2.3では、ファイル選択画面でフォルダーのショートカット（`.lnk`）を開くとリンク先に移動します。ファイルへのリンクは保存先フォルダーを開きます。また、Free-TVの日本向け一覧にある日テレNEWS、FNNプライムオンライン、MBSニュースの拡張子なしのHLS映像に対応しました。

## Quick start / はじめに

Extract the entire ZIP and run `turnTVPlayer.exe`. Keep `Updater.exe`, `turntv_decoder.exe` and `turntv.dll` in the same folder. Drop a video onto the player or press **Ctrl+O**. Click to pause or resume, double-click for borderless full screen, and press **Esc** to return.

ZIPをすべて展開し、`turnTVPlayer.exe`、`Updater.exe`、`turntv_decoder.exe`、`turntv.dll` を同じフォルダーに置きます。`turnTVPlayer.exe` を起動し、動画をドロップするか **Ctrl+O** で開きます。クリックで再生・一時停止、ダブルクリックで枠なし全画面、**Esc** で元に戻ります。

Drag the picture or bezel with the left mouse button to move both together. Press **0** to center the picture and restore 100% zoom.

### Portrait video and CRT rotation

Under **Picture → CRT rotation**, choose **Auto** to detect orientation when opening a file. **Off** shows the full portrait video upright with horizontal scanlines. It stays off until you select Auto. **90° clockwise**, **90° counterclockwise** and **180°** override the current file. Controls always stay upright.

- **Show portrait videos sideways** defaults to **Auto**. In Auto, portrait videos stay upright until you explicitly select a 90° rotation. **On** keeps them sideways and **Off** keeps them upright. This setting does not affect landscape videos or override CRT rotation set to Off or 180°.
- Choosing either 90° direction also saves your preferred direction for Auto under your Windows account. The default is clockwise.
- For a sideways recording stored as landscape video, use either 90° direction to turn it upright. **180°** displays the centered picture upside down.

映像またはベゼルを左ドラッグすると、両方をまとめて移動できます。**0キー**で倍率を100%に戻し、画面中央に配置します。

### 縦長動画とブラウン管回転

「映像調整」→「ブラウン管回転」で設定します。初期設定は「自動判定」です。「無効」を選んだ場合を除き、新しい動画ファイルを開くと「自動判定」に戻ります。操作画面は回転しません。

| 設定 | 動作 |
| --- | --- |
| 自動判定 | ファイルを開いたときに縦横比を判定します。縦長なら全体を表示し、横長なら選択した画面比率で中央を表示します。 |
| 無効 | 縦長動画は元の縦横比のまま全体を表示し、走査線は横向きになります。横長動画は選択した画面比率で中央を表示します。「自動判定」を選ぶまで、再起動しても無効のままです。 |
| 右90°・左90° | 縦長動画は処理方向を選択します。横長動画は映像を指定方向に回して表示します。 |
| 180° | 選択した画面比率の映像を上下逆のまま表示します。 |

「縦長を横に倒す」は次の3種類です。横長動画には影響しません。「ブラウン管回転」が「無効」または「180°」のときは、そちらを優先します。

| 縦長を横に倒す | 縦長動画の表示 |
| --- | --- |
| 自動（初期設定） | 通常は正立し、右90°・左90°を手動で指定したときだけ横倒しにします。 |
| 無効 | 正立表示にします。右90°・左90°は内部の処理方向にだけ反映します。 |
| 有効 | 全体を横倒しのまま表示します。 |

手動の角度指定は次のファイルを開くまで有効です。最後に選んだ右90°・左90°の向きはWindowsユーザーごとに記憶し、次回の自動判定でも使います。初期設定は右90°です。

## IPTV / Playlists

From v1.2.4, **✕** marks an entry that failed to show a picture. A successful retry clears the mark. **Remove ✕ items** removes marked entries from the playlist only. The original files stay on disk.

When tuning with **← / →** or **Prev Ch. / Next Ch.**, the player skips ✕ entries and local videos. If a station fails to start, it tries the next station in the same direction. It stops after one full pass if none play. To retry a marked station, select it directly in the **F9** playlist.

[Sample M3U for six channels tested in Japan on December 20, 2026](https://raw.githubusercontent.com/TSUISHI/TurnTV/main/docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u) · Use v1.2.3 or later for all six channels.

Press **F9** or choose **Playlist / IPTV**. Paste an HTTP(S) stream URL and choose **Play URL** to play it. For a channel list URL choose **Fetch M3U**, then double-click a station. You can also drop a UTF-8 M3U or M3U8 file onto the player.

**Left / Right** tunes the previous or next station while watching IPTV. The channel name flashes in the upper left. **Page Up / Page Down** navigates the full playlist, including local files. Order, names and URLs are saved locally in plain text. Press Play after restarting to return to the last selection.

## IPTVとプレイリスト

v1.2.4以降では、再生を試して映像が出なかった項目に **✕** が付きます。印は再起動後も残り、再生に成功すると消えます。「✕を一括削除」で印のある項目だけを一覧から外せます。元のファイルは削除されません。

**← / →** または「前の局」「次の局」で選局すると、✕の局と通常の動画ファイルを飛ばします。映像が出ない場合は、押したキーと同じ方向に次の局を試します。一周しても受信できなければ停止します。✕の局を再度試すには **F9** の一覧から直接選択してください。

[日本で再生を確認した6局のサンプルM3U（2026年12月20日時点）](https://raw.githubusercontent.com/TSUISHI/TurnTV/main/docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u) ・ 全6局の再生にはv1.2.3以降が必要です。

1. **F9** または「リスト / IPTV」で一覧を開きます。全画面ではマウスを動かして「リスト」を押します。
2. HTTP(S) の配信URLは「URLを再生」、チャンネル一覧のURLは「M3U取得」で追加します。取得後は局をダブルクリックして再生します。「開く」やドロップでも動画とM3U／M3U8（UTF-8、16 MiBまで）を追加できます。
3. IPTVの視聴中は **← / →** または「前の局」「次の局」で選局します。動画ファイルを飛ばし、最後の局の次は最初の局に戻ります。局名は左上に約0.25秒表示されます。
4. 局を選んで名前を編集し「名前変更」で確定します。↑・↓ボタンで順番を変更できます。「削除」はリストから外す操作です。元の動画ファイルは残ります。

HLSの配信マニフェストは1局として扱います。局名にはM3Uの `#EXTINF` の表示名、次に `tvg-name` を使用します。再生できない局でも左右キーで次の局へ移れます。

一覧、再生順、最後の選択は `user://turntvplayer_playlist.json` に自動保存されます。再起動後に再生を押すと、最後に選んだ項目から再開します。起動だけで配信先には接続しません。URLの認証情報も平文で保存されるため、このファイルの共有にはご注意ください。

## Windows版ダウンロード

[TurnTVPlayer v1.3.2（Windows x64 ZIP）](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip) ・ [ZIPのSHA-256](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip.sha256)

**旧版**　[v1.3.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.1/turnTVPlayer-Windows-x64.zip) ・ [v1.3.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.0/turnTVPlayer-Windows-x64.zip) ・ [v1.2.7](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.7/turnTVPlayer-Windows-x64.zip) ・ [v1.2.6](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.6/turnTVPlayer-Windows-x64.zip) ・ [v1.2.5](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.5/turnTVPlayer-Windows-x64.zip) ・ [v1.2.4](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.4/turnTVPlayer-Windows-x64.zip) ・ [v1.2.3](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.3/turnTVPlayer-Windows-x64.zip) ・ [v1.2.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.2/turnTVPlayer-Windows-x64.zip) ・ [v0.1.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.2/turnTVPlayer-Windows-x64.zip) ・ [v0.1.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.1/turnTVPlayer-Windows-x64.zip) ・ [v0.1.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.0/turnTVPlayer-Windows-x64.zip)

## 表示仕様

- 内部映像は **560×420**。420は色形式の「4:2:0」や480の意味ではなく、縦420画素です。
- 4:3では16:9動画の左右を各12.5%切ります。16:9では元の比率を保って映像全体を中央に収め、4:3動画は左右、さらに横長の動画は上下に黒帯を付けます。RF処理は両モードとも560×420で行い、表示時に横幅を調整します。
- DVD/DVなどの非正方形ピクセルも、サンプルアスペクト比を考慮して切り出します。
- プログレッシブ動画は420p。インターレース動画は **420ラインのラスターに210ラインずつ**、元動画のPTS順で交互に表示します（420i）。
- 420iでは直前のフィールドの絵を反対側の210ラインに残します。「映像調整」→「前フィールドの明るさ」で0（消灯）〜1（同じ明るさ）を指定できます。初期値は0.72です。自動判定・TFF・BFFで有効です。再生開始・シーク直後の最初のフィールドには前の映像を持ち越しません。
- 標準ではフィールドを分離してから縮小します。「映像調整」→「インターレース解除」をオンにすると、FFmpegのBWDIFで各フィールドの欠けたラインを補間し、59.94フィールド/秒なら59.94fpsの420pで表示します。プログレッシブ動画はそのままです。解除設定は終了時に保存されます。
- 29.97フレーム/秒のインターレース動画なら59.94フィールド/秒、25なら50フィールド/秒。再生を止めると映像・フィールド・音声も止まります。
- フィールド順は終了時の選択（自動／上先行 TFF／下先行 BFF／プログレッシブ）を次回起動時に復元します。初期値は「自動」です。
- 音声がある場合は、音声出力で消費したサンプル数を再生時計に使用します。シークでは音声・映像のバッファを破棄し、指定時刻前のデータを捨てます。
- 横長動画は選択した比率、縦長動画は元の縦横比を保って拡大縮小します。フィールド表示は通常の液晶上のラスター再現であり、HDMI信号自体をインターレース方式へ切り替える機能ではありません。
- 全フィールドを別々に見せるには、ディスプレイのリフレッシュレートと描画性能がフィールドレートを満たす必要があります。不足や表示遅延による省略は画面に表示します。

## ユーザープリセット

「映像調整」の一番下で「プリセットへ保存」を押すと、映像の調整値、ベゼル表示、映り込みの不透明度、インターレース解除、ブラウン管回転の設定と方向を1件保存します。プリセット列の右端にある「ユーザー」で呼び出せます。初回保存までは「ユーザー」は無効です。

他のプリセットへの切り替え、既定値へのリセット、アプリの終了では上書きされません。音量、最前面、画面全体表示は呼び出し時の状態を維持します。

## 画面全体表示

「映像調整」または右クリックで「画面全体表示」にチェックを入れると、ウィンドウ枠と上下の操作バーが消えます。映像の表示比率とベゼル設定を維持し、モニター全体を使って表示します。右クリックで設定を再表示できます。EscまたはF11で直前の表示に戻ります。通常の「全画面」ボタンは操作バーを残します。

## 再生機能

同じユーザーのプレーヤーをもう一度起動すると、既存のウィンドウを手前に出します。動画ファイルを指定した場合は、そのウィンドウで動画を開きます。Windowsではエクスプローラーから「プログラムから開く」で指定できます。ファイル名の受け渡しは同じPC内のループバック通信を使います。

通常表示・画面全体表示のどちらでも、映像上でマウスを動かすと下部に再生位置と時間が表示されます。バーをクリックまたはドラッグして移動できます。マウスが止まると約0.3秒で消えますが、バーの上にいる間やドラッグ中は表示を維持します。全画面ではバーと同時にマウスカーソルも消え、マウスを動かすとすぐに戻ります。映像調整やダイアログの表示中はカーソルを隠しません。全画面では、同じバーから再生・一時停止、前後15秒、消音・解除、音量調整、全画面解除もマウスで操作できます。実行した操作は映像左上に約0.25秒表示されます。

動画を開く／ドラッグ＆ドロップ、再生・一時停止、停止、シークバー、前後移動、音量、消音、全画面、リピートを備えます。
動画を開いたときや停止後に再生したときは、最初の映像を描画した直後に一度だけプレーヤーを手前に出そうとします。シーク、一時停止からの再開、自動リピートでは行いません。「常に最前面」の設定は変わりません。
MP4、MKV、AVI、MOV、WebM、MPEG/TS/VOBなど、同梱PyAV/FFmpegのデコーダーが対応するローカル動画を再生します。最初の動画・音声トラックを使用します。DRM動画と字幕表示には対応していません。

「映像調整」または右クリックから、TurnTVの信号劣化・色にじみ・RFノイズ・走査線・蛍光体マスク・ガンマ・画面カーブ・コンバージェンス・ハレーションを調整できます。
CRT Studio／Famicom RF／軽量プリセット、最前面設定、ベゼル表示のオン・オフも継承しています。
ベゼル画像はプレーヤーのシーンに埋め込み済みで、外部PNGは不要です。初回と旧設定からの移行時は表示をオンにします。
「映像調整」→「映り込みの不透明度」で0（反射なし）〜1（最大）に調整できます。初期値は0.75で、終了時に表示設定と一緒に保存します。
既存の「480i風」スイッチは表示せず、動画本来のフィールドを使用します。解除がオフならCRT効果を0にしても実フィールドの交互表示は維持します。
起動時は前回の通常ウィンドウの位置とサイズを復元します。全画面で終了した場合は切り替え前の位置に戻り、モニターを外してタイトルバーが画面外になる場合はメイン画面に戻ります。
設定はTurnTV用とは別の`turntvplayer_settings.json`へ終了時に保存します。

| 操作 | 動作 |
|---|---|
| Ctrl+O / 開く | 動画ファイル・M3U・M3U8を開く（複数選択可） |
| F9 | プレイリストを開く |
| PageUp / PageDown | 全項目の前へ／次へ |
| IPTV視聴中の ← / → | 前の局／次の局（Ctrl・Shiftを押していても選局） |
| 映像を左クリック | 再生・一時停止（ダブルクリックの判定後） |
| 映像を左ダブルクリック | 枠・操作バーのない画面全体表示と通常表示を切り替え。再生状態は維持 |
| Space | 再生・一時停止 |
| ↑ / ↓ | 音量を3%ずつ増減（消音解除） |
| 動画ファイルの ← / → | 前後15秒 |
| Ctrl + ← / → | 前後60秒 |
| Shift + ← / → | 前後180秒 |
| Ctrl + Shift + ← / → | 前後600秒 |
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

出力先は`dist/turnTVPlayer/`です。`turnTVPlayer.exe`、`Updater.exe`、`turntv_decoder.exe`、`turntv.dll`を含むフォルダーごと配布してください。同梱デコーダーがある配布版では、利用者のPCへのPythonインストールは不要です。ライセンス文書も同じフォルダーで配布してください。

## 検証

IPTVの受信、チャンネル切り替え、リストの復元は、FFmpegをPATHに入れて次のコマンドで検証できます。配信サーバーはテスト中だけPC内で動作します。最後の引数を省略するとソース版のみを検証します。

```powershell
python player/tests/check_iptv.py godot dist/turnTVPlayer/turnTVPlayer.exe
```

```powershell
python -m unittest discover -s player/tests -v
```

FFmpeg CLIがある場合、テストは人工のTFF/BFF動画を作成し、実際のフィールド分離・順序・50fields/sの時刻・シーク・PCMを検証します。FFmpeg CLIがなければそのテストのみスキップします。
Godot側の通しテスト（約2秒のインターレース・音声付き動画を指定）:

```powershell
godot --headless --path . --script player/tests/playback_smoke.gd -- "C:\Tests\interlaced.mpg"
```

シークとマウス操作のテストは、通常のプレーヤーを閉じた状態で次のように実行します。

```powershell
ffmpeg -f lavfi -i testsrc2=size=160x120:rate=2:duration=1400 -c:v mpeg4 -g 4 -q:v 5 "$env:TEMP/turntv-test.mp4"
godot --path . --script player/tests/controls_smoke.gd -- "$env:TEMP/turntv-test.mp4"
```

実際のGPU描画で前フィールドの色と明るさを検証するには、`godot --path . --script player/tests/field_lines.gd` を実行します。

デコード処理は`player/backend/decoder.py`、再生制御は`player/player.gd`、実フィールド表示は`player/player_display.gdshader`です。元のNTSC・CRTシェーダーおよびベゼルはTurnTVと共有しています。

参考: [FFmpeg separatefields](https://ffmpeg.org/ffmpeg-filters.html#separatefields)、[Godotコマンドライン](https://docs.godotengine.org/en/4.6/tutorials/editor/command_line_tutorial.html)。
