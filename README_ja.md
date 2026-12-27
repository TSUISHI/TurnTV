# TurnTV と TurnTVPlayer

[English](README.md) | 日本語

**TurnTVPlayer** は、手元の動画やIPTVの配信をブラウン管テレビ風に再生するWindows用動画プレーヤーです。動画をドロップし、映像をダブルクリックすると、ウィンドウ枠のない全画面で楽しめます。再生しながら、走査線の強さや色にじみ、テレビの枠（ベゼル）に映り込む光の濃さを調整できます。

**TurnTV** は、同じNTSC信号とブラウン管の効果をデスクトップの一部にかける画面キャプチャツールです。ドット絵を描きながら、ブラウン管に映したときの見え方を確認するために作りました。

## ダウンロード（Windows x64）

| アプリ | 用途 | ダウンロード |
|---|---|---|
| **TurnTVPlayer** | 動画ファイルやIPTVを再生 | [TurnTVPlayer v1.3.2（ZIP）](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip) |
| **TurnTV** | デスクトップの一部をリアルタイム表示 | [TurnTV v1.0.5（EXE）](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.5/TurnTV_v1.0.5.exe) |

[TurnTVPlayerのリリース情報とSHA-256](https://github.com/TSUISHI/TurnTV/releases/tag/player-v1.3.2) ・ [TurnTVのリリース情報](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.5)

**TurnTVPlayer v1.3.2 ZIP — SHA-256**

```text
51E900AA16D95C0D238296DB4675F0AC17DD119CB633D8E449778EC1FB2EF02D
```

**TurnTVPlayerの旧版（Windows x64 ZIP）**  [v1.3.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.1/turnTVPlayer-Windows-x64.zip) ・ [v1.3.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.0/turnTVPlayer-Windows-x64.zip) ・ [v1.2.7](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.7/turnTVPlayer-Windows-x64.zip) ・ [v1.2.6](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.6/turnTVPlayer-Windows-x64.zip) ・ [v1.2.5](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.5/turnTVPlayer-Windows-x64.zip) ・ [v1.2.4](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.4/turnTVPlayer-Windows-x64.zip) · [v1.2.3](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.3/turnTVPlayer-Windows-x64.zip) · [v1.2.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.2.2/turnTVPlayer-Windows-x64.zip) · [v0.1.2](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.2/turnTVPlayer-Windows-x64.zip) · [v0.1.1](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.1/turnTVPlayer-Windows-x64.zip) · [v0.1.0](https://github.com/TSUISHI/TurnTV/releases/download/player-v0.1.0/turnTVPlayer-Windows-x64.zip)

**TurnTVの旧版（Windows x64 EXE）**  [v1.0.4](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.4/TurnTV_v1.0.4.exe) · [v1.0.3](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.3/TurnTV_v1.0.3.exe) · [v1.0.2](https://github.com/TSUISHI/TurnTV/releases/download/v1.0.2/TurnTV_v1.0.2.exe)

## TurnTVPlayer

TurnTVPlayer v1.2.2以降は、OSの表示言語が日本語なら日本語、それ以外なら英語で表示します。チャンネル名やファイル名は元の表記のままです。

![TurnTVPlayerで4:3の動画を再生した例。ブラウン管の走査線とベゼルへの映り込み](docs/images/turnTVPlayersample.png)

### Windowsで動画を再生する

1. [TurnTVPlayerのZIPファイル](https://github.com/TSUISHI/TurnTV/releases/download/player-v1.3.2/turnTVPlayer-Windows-x64.zip)をダウンロードします。
2. ZIPをフォルダーごと展開します。`turnTVPlayer.exe`、`Updater.exe`、`turntv_decoder.exe`、`turntv.dll` は同じフォルダーに置いてください。配布版にはデコーダーが付属し、Pythonのインストールは不要です。
3. `turnTVPlayer.exe` を起動して動画をドロップするか、**Ctrl+O** でファイルを開きます。起動中にエクスプローラーから別の動画を開くと、同じウィンドウで再生します。

MP4、MKV、AVI、MOV、WebM、MPEGなど、付属のFFmpegが対応する形式を再生できます。映像と音声はそれぞれ最初のトラックを使用します。

**開く → ドライブ一覧 → Network** でPC名、共有フォルダーの順にダブルクリックします。検索中でも `\\PC名\共有名` を入力して「開く」を押せます。Windowsのネットワーク探索で見つからないPCも、共有パスが分かれば直接開けます。

### IPTVを視聴する

**F9** または「リスト / IPTV」でプレイリストを開きます。全画面ではマウスを動かして「リスト」を選びます。

| 手元にあるもの | 再生方法 |
|---|---|
| 1局の配信URL（HTTP／HTTPS、HLS対応） | URLを貼り付けて「URLを再生」を押します。 |
| チャンネル一覧のURL | URLを貼り付けて「M3U取得」を押し、見たい局をダブルクリックします。 |
| M3U／M3U8ファイル（UTF-8） | プレーヤーにドロップするか、**Ctrl+O** で開きます。 |

**← / →** で前の局・次の局に切り替わり、左上に局名が短く表示されます。マウスでも「前の局」「次の局」で選局できます。

左右キーやボタンでの選局時は、動画ファイルと **✕** の付いた局を飛ばします。映像が出ない局には **✕** を付け、押したキーと同じ方向に次の局を試します。一周しても受信できなければ停止します。

**F9** の一覧から局を直接選ぶと、再度受信を試せます。映像が出ると印が消えます。「✕を一括削除」で印の付いた項目だけを一覧から外せます。元のファイルは削除されません。

一覧で局名や並び順を変更できます。最後に選んだ項目も自動保存され、次回起動後に再生ボタンを押すとその項目を開きます。認証情報を含むURLもPCに平文で保存されるため、プレイリストの共有にはご注意ください。

#### 日本で再生を確認した6局（2026年12月20日時点）

[サンプルプレイリストをダウンロード（M3U）](https://raw.githubusercontent.com/TSUISHI/TurnTV/main/docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u) ・ [収録内容を見る](docs/playlists/TurnTVPlayer-Japan-2026-12-20.m3u)

M3UをTurnTVPlayerにドロップすると、ウェザーニュースLiVE、NHK WORLD JAPAN、ショップチャンネル、日テレNEWS、FNNプライムオンライン、MBSニュースの順に登録されます。**← / →** で選局できます。最後のニュース3局には **v1.2.3以降** が必要です。

配信URLは[Free-TVの日本向け一覧](https://github.com/Free-TV/IPTV/blob/master/lists/japan.md)から選びました。視聴できる局は地域や配信状況によって変わります。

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

### 映像の見え方

- **横長動画**　「映像調整」→「モニター」で4:3を選ぶと中央を切り出します。16:9では映像全体を中央に収め、4:3動画の左右に黒帯を付けます。RF処理はどちらも560 × 420画素です。映像上でホイールを回すと10～800%の範囲で拡大・縮小できます。DVDやDVなど、画素が正方形でない映像でも元の縦横比を考慮します。
- **インターレースの動きを残す**　奇数・偶数ラインを縮小前に分離し、210ラインずつ交互に更新します。毎秒29.97フレームの映像なら毎秒59.94フィールドで再生します。直前のフィールドは初期設定で72%の明るさで残ります。「前フィールドの明るさ」で0～100%に調整できます。
- **全ラインを毎回表示する**　プログレッシブ動画は420ラインすべてを使います。インターレース動画でも「インターレース解除」をオンにすると、FFmpegのBWDIFで各フィールドの欠けたラインを補間します。フィールド順は自動判定のほか、上先行（TFF）・下先行（BFF）も選べます。

すべてのフィールドを個別に表示するには、動画のフィールドレートに見合うディスプレイのリフレッシュレートと描画性能が必要です。表示が間に合わず省略したフィールド数は、画面下部に表示されます。

### 再生中の操作

左右キーの秒数指定は動画ファイル用です。IPTVではCtrlやShiftを押していても選局になります。

| 操作 | 動作 |
|---|---|
| F9 | プレイリストを開く |
| PageUp / PageDown | 動画ファイルを含む一覧の前後に移動 |
| 映像をクリック / Space | 再生・一時停止 |
| 映像をダブルクリック | 枠なし全画面と通常表示を切り替え |
| 映像上でマウスを動かす | 操作バーを表示。動画ファイルではクリックやドラッグでシーク |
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

[TurnTV v1.0.5（Windows x64）](https://github.com/TSUISHI/TurnTV/releases/tag/v1.0.5) から `TurnTV_v1.0.5.exe` をダウンロードして起動します。このファイルは画面キャプチャ用の単体実行ファイルです。ソースから起動する場合は `godot --path .` を実行します。

複数のモニターを使う場合は、範囲選択中に **← / →** で取得元を切り替えられます。TV画面の右クリックメニューから **「取得元モニターを選択」** で直接指定することもできます。範囲を確定するとTVは元のモニターに戻ります。Escで再選択を取り消せます。

右クリックで「アプリ設定」を開き、「ベゼル表示（映り込み）」をオンにすると、映像の縦横比に合わせて枠が付きます。「映り込みの不透明度」は初期値が0.34で、0にすると枠を残して反射だけを消せます。

画面が暗くなったら、映したい範囲をドラッグして囲みます。選んだ範囲が別ウィンドウに表示され、元の画面の変化がリアルタイムで反映されます。

選んだ範囲がアプリのウィンドウの中にある場合（ほかのアプリのアイコンなど）、そのウィンドウを動かすと映す範囲も付いていきます。画面上の同じ位置を映したいときは、「アプリ設定」→「映す範囲をウィンドウに追従」をオフにしてください。v1.0.3以降は、PowerShellを起動せずにTurnTV本体でウィンドウの位置を監視します。初回利用時に、EXEに内蔵した監視用DLLをユーザーフォルダーへ展開します。デスクトップの壁紙やタスクバーの上では追従しません。

| 操作 | 動作 |
|---|---|
| 左クリック | キャプチャ範囲を選び直す |
| 左ドラッグ | 映す場所を移動 |
| 中ボタンドラッグ | ウィンドウを移動 |
| ウィンドウの外周をドラッグ | ウィンドウのサイズを変更 |
| マウスホイール | 表示を拡大・縮小 |
| 右クリック | 設定パネルを開閉 |
| 右上の ✕ / Esc | 設定を保存して終了 |

TurnTVはWindowsの表示言語が日本語なら日本語、それ以外なら英語で表示します。

TurnTVではベゼル表示の初期設定はオフです。「アプリ設定」→「ベゼル表示（映り込み）」で切り替えられます。画面キャプチャの詳細は [日本語仕様書](SPEC_Turn_ja.md)（[English](SPEC_TurnTV.md)）をご覧ください。

<details>
<summary>PowerShellで TurnTV_v1.0.5.exe のハッシュを確認する</summary>

```powershell
Get-FileHash TurnTV_v1.0.5.exe -Algorithm SHA256
```

画面キャプチャ版の実行ファイルに対応するSHA-256は次の値です。

```text
4C1DC89A37CE0B22DBCD5739A7DE558F8DAD864FF95E5C089377CE3F2AA98DC8
```

</details>

## ブラウン管の表現と描画負荷

両アプリはGodot 4.6のGL Compatibilityレンダラーを使用します。第1段のシェーダーでNTSCコンポジット信号の特性を再現し、第2段でウィンドウの表示解像度に合わせてブラウン管の映像を描きます。ベゼルには処理後の映像を上下左右に反射させ、外側ほどぼかしながら暗くします。

高解像度で動作が重いときは「軽量」プリセットを試してください。個別に調整する場合は、ハレーション強度、RGBの横・縦ずれ、水平シャープネスを順に下げるか、ウィンドウを小さくすると描画負荷を抑えられます。TurnTVではキャプチャ間隔を長くするとCPU負荷も下げられます。

2段構成のシェーダーとベゼルは製作中の自作ゲームから移植しました。プリセットや光学効果は [ShaderGlass](https://github.com/mausimus/ShaderGlass) を、同期の揺れ、離調、カラーバーストの変動、RFノイズの表現は [famicom-rf-hackrf-decoder](https://github.com/GOROman/famicom-rf-hackrf-decoder) を参考に、Godot向けに独自に実装しています。
