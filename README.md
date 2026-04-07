# show-directory-tree

指定パス以下のディレクトリツリーを表示し、各ディレクトリのファイル数・ディレクトリ数・最新更新日を併記する PowerShell スクリプトです。

## 使い方

```powershell
.\ShowDirectoryTree.ps1 [-p <Path>] [-d <Depth>] [-r] [-a <yyyy-MM-dd>]
```

### パラメータ

| パラメータ | エイリアス | 説明 | デフォルト |
|---|---|---|---|
| `-Path` | `-p` | ツリー表示の起点となるディレクトリパス | カレントディレクトリ |
| `-Depth` | `-d` | 表示する階層の深さ | `0`（無制限） |
| `-Recurse` | `-r` | 配下すべてのファイル・ディレクトリを再帰的に合算カウント | オフ |
| `-After` | `-a` | 指定日以降に更新されたファイル数のみを表示し、該当なしのディレクトリは非表示（`yyyy-MM-dd` 形式） | なし |

### 実行例

リポジトリに含まれる `sample` ディレクトリで動作を試せます。

```powershell
# 基本的なツリー表示
.\ShowDirectoryTree.ps1 -p .\sample

# 2階層まで表示
.\ShowDirectoryTree.ps1 -p .\sample -d 2

# 再帰的にカウントを合算
.\ShowDirectoryTree.ps1 -p .\sample -d 1 -r

# 指定日以降に更新されたファイル数を表示
.\ShowDirectoryTree.ps1 -p .\sample -r -a 2025-01-01
```

### 出力例

通常モード (`.\ShowDirectoryTree.ps1 -p .\sample`):

```
sample                       0 files  3 dirs  latest: ----------
+-- assets                   0 files  2 dirs  latest: ----------
|   +-- images               1 files  0 dirs  latest: 2026-04-07
|   +-- styles               1 files  0 dirs  latest: 2026-04-07
+-- docs                     2 files  0 dirs  latest: 2026-04-07
+-- src                      1 files  2 dirs  latest: 2026-04-07
    +-- components           2 files  0 dirs  latest: 2026-04-07
    +-- utils                1 files  0 dirs  latest: 2026-04-07
```

再帰モード (`.\ShowDirectoryTree.ps1 -p .\sample -d 1 -r`):

```
sample                       8 files  7 dirs  latest: 2026-04-07
+-- assets                   2 files  2 dirs  latest: 2026-04-07
+-- docs                     2 files  0 dirs  latest: 2026-04-07
+-- src                      4 files  2 dirs  latest: 2026-04-07
```

## 動作要件

- Windows PowerShell 5.1 以上 / PowerShell 7 以上
