# アセットマネジメント向けエージェント型AI

Snowflake CoWork、Cortex Agents、Cortex Analyst、Cortex Searchを使用して、投資管理向けの完全なマルチエージェントAIシステムを構築します。

## 構成コンポーネント

| コンポーネント | 数量 | 説明 |
|--------------|------|------|
| **Cortex Agents** | 8 | ポートフォリオマネジメント、リサーチ、クライアントアドバイザリー、エグゼクティブリーダーシップ、リスク＆コンプライアンス、オペレーション、プライベートクレジット、プライベートエクイティ |
| **セマンティックビュー** | 17 | 構造化データクエリ用Cortex Analystモデル |
| **検索サービス** | 11 | ブローカーリサーチ、決算書類、SEC提出書類、プレスリリースにまたがるドキュメント検索 |
| **エージェントスキル** | 36 | 特化型ワークフロー（バックテスト、モンテカルロ、メモ生成など） |
| **データテーブル** | 60以上 | SEC提出書類付きの実証券503銘柄＋生成ポートフォリオ |
| **MLノートブック** | 3 | ファクター探索、マーケットレジーム検出、クレジットリスクモデリング |

---

## クイックスタート（約1時間）

### ステップ1: Gitワークスペースの作成

1. **Projects > Workspaces** に移動
2. **「+」** → **「Gitリポジトリから」** をクリック
3. Repository URL: `https://github.com/sfc-gh-kmotokubota/sfguide-agentic-ai-for-asset-management-ja.git`
4. 認証: パブリックリポジトリ（認証不要）
5. ワークスペースに名前を付ける（例：`SAM_DEMO_WORKSPACE`）

### ステップ2: セットアップの実行（約45〜60分）

ワークスペース内で [`scripts/setup.sql`](scripts/setup.sql) を開きます。

**スクリプト先頭の Section 0 にある `$ws_name` を、ステップ1で作成したワークスペース名に変更してください。** 名前を確認したい場合は `SHOW WORKSPACES IN ACCOUNT` を実行します。編集が必要なのはこの1か所のみです。

次に、`ACCOUNTADMIN` ロールでスクリプト全体を実行します。Section 1〜8 でインフラストラクチャが作成されます：
- すべてのスキーマを持つ `SAM_DEMO` データベース（および `FSI_DEMO_CONFIG`）
- 2つのウェアハウス（`SAM_DEMO_EXECUTION_WH` と `SAM_DEMO_CORTEX_WH`）
- 必要な権限を持つ `FSI_DEMO_BUILD_ROLE`（ビルド用）と `SAM_DEMO_USER_ROLE`（デモ利用用）
- コンピュートプール（Code Bundle用 `SAM_DEMO_BUNDLE_POOL`、MLノートブック用 `SAM_DEMO_ML_POOL`）
- マーケットプレイスデータ共有（Snowflake Public Data - 無料）の自動インストール
- Cortex AI有効化および Snowflake CoWork における `SAM_DEMO_USER_ROLE` 向けのエージェントアクセス権限

続いて Section 9 がワークスペースから Code Bundle（`SAM_DEMO.AI.SAM_BUILD_BUNDLE`）を作成してビルドを実行し、以下を順次構築します：
- 実証券データからのディメンション・ファクトテーブル
- Snowflake Marketplace からのマーケットデータ（SEC提出書類、価格、セグメント）
- 70以上のテンプレートからのドキュメントコーパス
- セマンティックビュー、検索サービス、ツール、MLモデル
- スキルを備えた全8体のCortex Agent

パッケージは `code_bundle.yml` から宣言的にインストールされるため、手動の `pip install`、カーネル再起動、「Run」クリックは不要です。

デフォルトのビルドは `--skip-automation` 付きで実行されるため、デモデータはビルド日時点で固定され、スケジュールタスクは起動しません。デモデータを最新に保ちたい場合は、ビルド後に週次リフレッシュタスク（`SAM_WEEKLY_BUNDLE` / `WEEKLY_REFRESH_TASK`、毎週月曜に価格・ドキュメント・ブリーフィングを更新）を導入してください：

```sql
EXECUTE CODE BUNDLE SAM_DEMO.AI.SAM_BUILD_BUNDLE
    ENTRYPOINT = 'python/workspace_main.py'
    ARGUMENTS  = ('--scope', 'automation');
```

> `CREATE OR REPLACE CODE BUNDLE` の結果に *"source directory ... does not exist or contains no files"* と表示された場合、`$ws_name` がワークスペース名と一致していません。これはエラーではなく警告のみとなるため、続行する前に `$ws_name` を修正して再実行してください（そのまま進むと後続のビルドがエントリポイント不足で失敗します）。

### ステップ3: エージェントの使用

1. **AI & ML > Snowflake CoWork** に移動
2. 任意のエージェントを選択
3. 質問を開始！

---

## エージェント一覧

| エージェント | ロール | 主な機能 |
|------------|--------|---------|
| **Portfolio Management Copilot** | ポートフォリオマネージャー | 保有銘柄、アトリビューション、リスク、バックテスト、モンテカルロ、パフォーマンスナラティブ |
| **Research Copilot** | リサーチアナリスト | 株式リサーチレポート、決算インテリジェンス、競合分析、投資メモ |
| **Client Advisory Copilot** | クライアントリレーションズ | ミーティングブリーフ、クライアントレター、RFP対応、フロー分析 |
| **Executive Leadership Copilot** | 経営幹部 | 会社KPI、戦略ランキング、競合インテリジェンス、M&Aシミュレーション |
| **Risk & Compliance Copilot** | リスクオフィサー | ポジション制限、マンデート違反、ESG監視、規制調査 |
| **Operations Copilot** | ミドルオフィス | 決済追跡、照合、NAV、コーポレートアクション |
| **Private Credit Copilot** | クレジットPM | コベナンツ監視、ディールパイプライン、借り手財務状況、信用PDモデル |
| **Private Equity Copilot** | PE PM | ディールソーシング、デューデリジェンス、バリュークリエーション追跡 |

---

## デモシナリオ

### プレゼンタースクリプト（英語PDF）

Snowflake CoWork でエージェントを選択し、最初のプロンプトから始めてエージェントの提案に沿って進めます。各シナリオにはフォローアップ質問・想定回答・トーキングポイントを含むプレゼンタースクリプト（PDF）が用意されています：

| エージェント | シナリオ | 最初のプロンプト例 | スクリプト |
|------------|---------|------------------|-----------|
| Portfolio Management | ポートフォリオインサイト＆ベンチマーク比較 | *What are my top 10 holdings by market value in the SAM Technology & Infrastructure portfolio?* | [PDF](docs/demo_scripts/01_portfolio_insights_and_benchmarking.pdf) |
| Portfolio Management | パフォーマンス要因分解 | *Break down the performance attribution for SAM Global Flagship portfolio versus S&P 500 for the most recent quarter. What drove our performance?* | [PDF](docs/demo_scripts/02_performance_decomposition.pdf) |
| Research | 投資メモ作成（NVDA） | *What is the latest research saying about AI and cloud computing opportunities in technology companies?* | [PDF](docs/demo_scripts/03_investment_memo_nvda.pdf) |
| Risk & Compliance | 集中度違反の検知・是正・検証 | *Run a concentration check across all portfolios using the latest month-end holdings. Show me any positions above the 6.5% warning threshold, sorted by weight.* | [PDF](docs/demo_scripts/04_concentration_breach_remediation.pdf) |
| Client Advisory | RFP回答作成 | *I need to prepare an RFP response for a pension fund that wants an ESG equity mandate.* | [PDF](docs/demo_scripts/05_rfp_response.pdf) |
| Operations | NAVおよび決済監視 | *Show me all failed settlements from the past 3 business days and help me understand what's causing them.* | [PDF](docs/demo_scripts/06_nav_and_settlement_monitoring.pdf) |
| Executive Leadership | 経営陣向け包括ブリーフィング | *Prepare a complete executive briefing for the board covering firm-wide AUM and performance across all strategies, client flow analysis with any concentration concerns, our top and bottom performing strategies with context, and relevant investment philosophy positioning that explains our current strategic direction. Generate a professional PDF for board distribution.* | [PDF](docs/demo_scripts/07_complete_executive_briefing.pdf) |
| Private Equity | 投資先企業パフォーマンス＆バリュークリエーション | *Give me an overview of our portfolio company performance. Which companies are on track and which need attention?* | [PDF](docs/demo_scripts/08_portfolio_company_performance.pdf) |
| Private Credit | コベナンツ違反調査 | *Check for covenant breaches across the portfolio. Show me any borrowers with breaches or headroom below 10%.* | [PDF](docs/demo_scripts/09_covenant_breach_investigation.pdf) |

デモ基準日はビルド時点で Snowflake Public Data 共有に存在する最新価格日となり、ポジションは月末ベースのため「現在」は直近月末を指します。エージェントはライブデータから回答するため、数値はデータ更新に応じて変動します。

### 日本語デモシナリオガイド

日本語での詳細な会話フローと解説は以下を参照してください：

- [ポートフォリオマネジメントシナリオ](docs/demo_scenarios_portfolio_management.md)
- [リサーチアナリストシナリオ](docs/demo_scenarios_research.md)
- [クライアントアドバイザリーシナリオ](docs/demo_scenarios_client_advisory.md)
- [リスク＆コンプライアンスシナリオ](docs/demo_scenarios_risk_compliance.md)
- [オペレーションシナリオ](docs/demo_scenarios_operations.md)
- [エグゼクティブリーダーシップシナリオ](docs/demo_scenarios_executive_leadership.md)
- [プライベートエクイティシナリオ](docs/demo_scenarios_private_equity.md)
- [プライベートクレジットシナリオ](docs/demo_scenarios_private_credit.md)
- [MLノートブックシナリオ](docs/demo_scenarios_ml.md)
- [全シナリオ概要](docs/demo_scenarios.md)

---

## プロジェクト構造

```
code_bundle.yml                 <- Code Bundle ランタイム・パッケージ定義
python/
├── workspace_main.py           <- ビルドエントリーポイント（setup.sql の Code Bundle から実行）
├── weekly_refresh_main.py      <- 週次リフレッシュ運用 CLI（status / deploy / catch-up / pause / resume）
├── config.py                   <- 中央設定
├── ai/
│   ├── agents/                 <- 8つのエージェント定義
│   ├── semantic_view_definitions/ <- 17のセマンティックビュー YAML 定義
│   ├── tools/                  <- UDF/SP（バックテスト、モンテカルロ、PDF生成、MLモデル等）
│   ├── builder.py              <- AIオーケストレーション
│   ├── cortex_search.py        <- 検索サービス作成
│   └── semantic_views.py       <- セマンティックビュー作成
├── data/
│   ├── structured.py           <- ディメンション/ファクト生成
│   ├── market_data.py          <- マーケットプレイスデータ統合
│   ├── unstructured.py         <- ドキュメントコーパス生成
│   ├── pipelines.py            <- ストリーム/タスクパイプラインインフラ
│   ├── refresh_state.py        <- 週次リフレッシュ状態管理
│   └── ...
├── core/                       <- ハイドレーションエンジン、PDFエクスポート
└── utils/                      <- DBヘルパー、SQLユーティリティ、ロギング

data/
├── skills/                     <- 36のエージェントスキル定義
└── reference_data/             <- YAML設定ファイル

content_library/                <- ドキュメントテンプレート

notebooks/
├── factor_discovery.ipynb          <- ファクター探索ノートブック
├── market_regime_detection.ipynb   <- マーケットレジーム検出
└── credit_risk_model.ipynb         <- クレジットリスクモデリング

docs/
├── data_model.md               <- データモデル定義
├── data_lineage.md             <- データリネージ
├── demo_scripts/               <- プレゼンタースクリプト（PDF 9件）
└── demo_scenarios*.md          <- 日本語デモシナリオガイド

scripts/
├── setup.sql                   <- インフラDDLおよび Code Bundle ビルド（最初に実行）
└── teardown.sql                <- setup.sql が作成した全オブジェクトを削除
```

---

## クリーンアップ

ワークスペースで [`scripts/teardown.sql`](scripts/teardown.sql) を開き、`ACCOUNTADMIN` ロールでスクリプト全体を実行してください。週次リフレッシュタスクを停止し、`SAM_DEMO` および `FSI_DEMO_CONFIG` データベース（任意で `SNOWFLAKE_PUBLIC_DATA_FREE`）、両コンピュートプール、両ウェアハウス、両ロールを削除します。

Gitワークスペース自体は保持されます。また、`FSI_DEMO_BUILD_ROLE` と `FSI_DEMO_CONFIG` は他の FSI デモと共有されるため、同じアカウントで別デモを使用している場合は実行前に該当の削除行を取り除いてください。

---

## 前提条件

- Cortex機能が有効なSnowflakeアカウント
- `ACCOUNTADMIN` ロール（初期セットアップ用）
- Snowflake CoWork が利用可能
- このGitリポジトリから作成した Snowflake Workspace（ステップ1）

---

## 参考ドキュメント

- [Snowflake CoWorkドキュメント](https://docs.snowflake.com/en/user-guide/snowflake-intelligence)
- [Cortex Agentsガイド](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents)
- [Cortex Searchドキュメント](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-search)
- [Cortex Analystドキュメント](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-analyst)

---

## ライセンス

Apache-2.0 — 詳細は [LICENSE](LICENSE) を参照してください。

---

## 謝辞

このリポジトリは [Snowflake-Labs/sfguide-agentic-ai-for-asset-management](https://github.com/Snowflake-Labs/sfguide-agentic-ai-for-asset-management) の日本語翻訳版です。
