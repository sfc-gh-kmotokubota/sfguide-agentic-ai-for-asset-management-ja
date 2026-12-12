# SAM Demo - データモデル

本ドキュメントでは、Simulated Asset Management（SAM）のビルドによって作成されるすべてのデータベースオブジェクトを一覧化します。内容は `python/` および `scripts/setup.sql` のビルドコードに基づいており、各テーブルには作成元関数を明記しています。データフロー、依存関係、および週次リフレッシュについては [`docs/data_lineage.md`](data_lineage.md) を参照してください。

オブジェクト名は Snowflake 上の格納形式（大文字）で表記しています。週次リフレッシュにより大半のファクトテーブルが拡張されるため、行数は記載していません。

---

## 1. 概要

### 1.1 データベースとスキーマ

| データベース / スキーマ | 内容 | 作成元 |
|---|---|---|
| `SAM_DEMO.RAW` | ドキュメントステージ、生ドキュメントテーブル、ストリームおよびパイプラインタスク、ドキュメントビンテージログ | `scripts/setup.sql`, `python/data/pipelines.py` |
| `SAM_DEMO.CURATED` | ディメンションおよびファクトモデル、分析ビュー、ドキュメントコーパス、シグナルおよびインサイト | `python/data/structured.py`, `python/data/market_data.py`, `python/ai/*` |
| `SAM_DEMO.MARKET_DATA` | Snowflake Marketplace 由来の市場・参照データ、および派生 NLP スコア | `python/data/market_data.py`, `python/data/structured.py` |
| `SAM_DEMO.ML` | 特徴量ビュー、Feature Store エンティティおよび Feature View、学習データセット、登録モデル、モデル出力テーブル | `python/ai/tools/ml_models.py` |
| `SAM_DEMO.AI` | セマンティックビュー、Cortex Search サービス、カスタムツール、エージェント、ツール結果テーブル、ステージ、タスク、および Code Bundle | `python/ai/builder.py`, `python/data/automation.py` |
| `FSI_DEMO_CONFIG.APP` | `REFRESH_STATE`（週次リフレッシュのウォーターマーク） | `python/data/cadence.py` |
| `SNOWFLAKE_PUBLIC_DATA_FREE` | Snowflake Public Data (Free) Marketplace リスティング（すべての実市場データのソース） | `scripts/setup.sql` |

マーケットプレイスのデータベースとスキーマは `python/config.py` の `REAL_DATA_SOURCES` で設定されており、ソーステーブル名は `data/reference_data/data_sources.yaml` に記載されています。

### 1.2 アカウントレベルオブジェクト

| オブジェクト | 種別 | 詳細 |
|---|---|---|
| `SAM_DEMO_EXECUTION_WH` | ウェアハウス | LARGE。ビルド、エージェントツール、タスク用 |
| `SAM_DEMO_CORTEX_WH` | ウェアハウス | MEDIUM。Cortex Search サービス用 |
| `SAM_DEMO_BUNDLE_POOL` | コンピュートプール | 1ノード、`GEN_X64_G2_4`。両 Code Bundle を実行 |
| `SAM_DEMO_ML_POOL` | コンピュートプール | 1ノード、`MEM_X64_G2_8`。ML ノートブック用 |
| `FSI_DEMO_BUILD_ROLE` | ロール | 全オブジェクトの所有・ビルド用 |
| `SAM_DEMO_USER_ROLE` | ロール | エージェントおよびノートブックの実行用 |

### 1.3 ビルドステップ

`python/workspace_main.py` は以下の順序でオブジェクトを構築します。`--scope` でサブセットを指定できます（`all`, `data`, `ml`, `ai`, `semantic`, `search`, `agents`, `signals`, `morning-brief`, `earnings-insights`, `automation`）。

| ステップ | スコープ | 作成されるもの |
|---|---|---|
| 1 Foundation | data | データベース、スキーマ、コアディメンション |
| 2 Market data | data | `MARKET_DATA` テーブル、`FACT_RECOMMENDATION`、インサイダー・機関投資家保有 |
| 3 Curated | data | ポジション、取引、ESG、リスク、オペレーション、プライベートマーケット、アトリビューション、モデリングビュー |
| 4 Pipelines | data | カバレッジユニバース、ドキュメントパイプラインおよびコーパス、ESG論争 |
| 5 NLP | data | トランスクリプト NLP スコア、隠れファクターエクスポージャー |
| 5b ML | data, ml | 特徴量ビュー、Feature Store、学習済みモデル、モデル出力テーブル、`PREDICT_BORROWER_PD` |
| 6 AI | ai, semantic, search, agents | インサイト・シグナル・テーゼテーブル、セマンティックビュー、検索サービス、ツール、エージェント、スキル、評価データセット、プロアクティブタスク |
| 7 Signals and briefings | signals, morning-brief | `FACT_SIGNALS` および `FACT_PROACTIVE_INSIGHTS` の初期投入 |
| 8 Earnings | earnings-insights | `FACT_EARNINGS_INSIGHTS` |
| 9 Automation | data, automation | `CODE_BUNDLE_STAGE`, `SAM_WEEKLY_BUNDLE`, `WEEKLY_REFRESH_TASK` |

---

## 2. CURATED スキーマ

特記なき場合、ビルダーは `python/data/structured.py` にあります。

### 2.1 ディメンション

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `DIM_ISSUER` | Table | ビルド全体を駆動する発行体マスタ | PK `ISSUERID`; `ULTIMATEPARENTISSUERID`, `CIK`, `PRIMARYTICKER`, `LEGALNAME`, `GICS_SECTOR`, `TIER` | `build_dim_issuer` |
| `DIM_SECURITY` | Table | 発行体あたり1証券のマスタ | PK `SECURITYID`; FK `ISSUERID`; `TICKER`, `FIGI`, `ASSETCLASS`, `ISACTIVE` | `build_dim_security` |
| `DIM_PORTFOLIO` | Table | SAM ポートフォリオ | PK `PORTFOLIOID`; FK `BENCHMARKID`; `PORTFOLIONAME`, `STRATEGY`, `BASECURRENCY` | `build_dim_portfolio` |
| `DIM_PORTFOLIO_MANAGER` | Table | ポートフォリオマネージャー名簿 | PK `PM_ID`; `PM_NAME`, `TEAM`, `AUM_CAPACITY` | `build_dim_portfolio_manager` |
| `FACT_PORTFOLIO_PM_ASSIGNMENT` | Table | ポートフォリオとマネージャーの割り当て | FKs `PORTFOLIOID`, `PM_ID` | `build_dim_portfolio_manager` |
| `DIM_BENCHMARK` | Table | ベンチマーク | PK `BENCHMARKID`; `BENCHMARKNAME`, `PROVIDER` | `build_dim_benchmark` |
| `DIM_PORTFOLIO_IPS` | Table | ポートフォリオごとの投資方針（IPS）制限 | PK `IPSID`; FK `PORTFOLIOID`; `EQUITYTARGETPCT`, `MAXSINGLEISSUERPCT`, `MAXSECTORPCT`, `MAXDRAWDOWNPCT` | `build_dim_portfolio_ips` |
| `DIM_SUPPLY_CHAIN_RELATIONSHIPS` | Table | 発行体間のサプライヤー・顧客関係 | PK `RELATIONSHIPID`; FKs `COMPANY_ISSUERID`, `COUNTERPARTY_ISSUERID`; `COSTSHARE`, `REVENUESHARE`, `CRITICALITYTIER` | `build_dim_supply_chain_relationships` |
| `DIM_COUNTERPARTY` | Table | 取引カウンターパーティ | PK `COUNTERPARTYID`; `HISTORICALFAILRATE`, `AVERAGESETTLEMENTTIME`, `RISKRATING` | `build_dim_counterparty` |
| `DIM_CUSTODIAN` | Table | カストディアン | PK `CUSTODIANID`; `CUSTODIANTYPE`, `SERVICELEVEL` | `build_dim_custodian` |
| `DIM_CLIENT` | Table | 機関投資家クライアント | PK `CLIENTID`; `CLIENTTYPE`, `REGION`, `AUM_WITH_SAM`, `ACCOUNTSTATUS` | `build_dim_client` |
| `DIM_CLIENT_MANDATES` | Table | ポートフォリオごとのマンデート制約 | FK `PORTFOLIOID`; `POSITION_CHANGE_APPROVAL_THRESHOLD_PCT`, `MIN_ESG_RATING`, `MAX_REBALANCING_FREQUENCY_DAYS` | `build_client_mandate_data` |
| `DIM_MODEL_PORTFOLIO` | Table | モデルポートフォリオ | PK `MODELPORTFOLIOID`; FK `BENCHMARKID`; `STRATEGY`, `REBALANCEFREQUENCY` | `build_dim_model_portfolio` |
| `DIM_STRESS_SCENARIOS` | Table | ストレスシナリオカタログ | PK `SCENARIO_ID`; `SCENARIO_TYPE`, `SEVERITY`, `HISTORICAL_REFERENCE` | `build_attribution_tables` |
| `DIM_COVERAGE_UNIVERSE` | Table | ドキュメント生成を駆動するリサーチカバレッジユニバース | FK `ISSUERID`; `TICKER`, `GICS_SECTOR`, `ADDED_AT` | `python/data/coverage_universe.py:build_coverage_universe` |
| `DIM_SECTOR_VALUATION` | Table | 公正価値算出用セクターPER倍率 | PK `GICS_SECTOR`; `BASEPE`, `DEFAULTPE` | `python/data/recommendations.py:build_dim_sector_valuation` |
| `DIM_BROKER_BIAS` | Table | ブローカーごとの定常バリュエーション傾き | PK `BROKERNAME`; `BIASPCT`, `JITTERHALFWIDTHPCT` | `python/data/recommendations.py:build_dim_broker_bias` |

### 2.2 ポジション、取引、ESG、ファクター、ベンチマーク

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `FACT_TRANSACTION` | Table | 取引元帳（ポジションの信頼できる唯一の情報源） | PK `TRANSACTIONID`; FKs `PORTFOLIOID`, `SECURITYID`; `TRADEDATE`, `QUANTITY`, `PRICE`, `GROSSAMOUNT_LOCAL` | `build_fact_transaction` |
| `FACT_POSITION_DAILY_ABOR` | Table | 月末 ABOR 保有残高 | PK (`HOLDINGDATE`, `PORTFOLIOID`, `SECURITYID`); `QUANTITY`, `MARKETVALUE_BASE`, `COSTBASIS_BASE`, `PORTFOLIOWEIGHT` | `build_fact_position_daily_abor` |
| `FACT_ESG_SCORES` | Table | 証券ごとの ESG スコア | FK `SECURITYID`; `SCORE_DATE`, `SCORE_TYPE`, `SCORE_VALUE`, `SCORE_GRADE` | `build_esg_scores` |
| `FACT_ESG_CONTROVERSY` | Table | NGO レポートから抽出した論争イベント | FKs `SECURITYID`, `ISSUERID`; `SEVERITY`, `CATEGORY`, `REPORTDATE`, `ISACTIVE` | `build_fact_esg_controversy` |
| `V_ESG_LATEST` | View | 証券ごとの最新 ESG スコア | `SECURITYID`; `ESG_SCORE`, `ESG_GRADE`, `ESG_SCORE_DATE` | `build_v_esg_latest` |
| `V_HOLDINGS_WITH_ESG` | View | ESG・リターン付き保有残高 | `PORTFOLIOID`, `SECURITYID`, `HOLDINGDATE`; `MARKETVALUE_BASE`, `ESG_SCORE`, `YTD_RETURN_PCT` | `build_v_holdings_with_esg` |
| `V_SECURITY_RETURNS` | View | 日次・MTD・QTD・YTD リターン | `SECURITYID`, `PRICE_DATE`; `PRICE_CLOSE`, `DAILY_RETURN_PCT`, `YTD_RETURN_PCT` | `build_security_returns_view` |
| `V_SECURITY_RETURNS_LATEST` | View | 最新リターンスナップショット | `SECURITYID`; `RETURNS_DATE`, `LATEST_PRICE`, `MTD_RETURN_PCT` | `build_security_returns_view` |
| `V_SECURITY_LOG_RETURNS` | View | 複数期間の対数リターン | `SECURITYID`, `PRICE_DATE`; `LOG_RETURN_DAILY`, `LOG_RETURN_21D`, `LOG_RETURN_252D` | `build_portfolio_modelling_views` |
| `FACT_FACTOR_EXPOSURES` | Table | 証券ごとのファクターベータ | `SECURITYID`, `EXPOSURE_DATE`, `FACTOR_NAME`; `EXPOSURE_VALUE`, `R_SQUARED` | `build_factor_exposures` |
| `FACT_BENCHMARK_HOLDINGS` | Table | ベンチマーク構成銘柄（SEC N-PORT 由来） | FKs `BENCHMARKID`, `SECURITYID`; `HOLDING_DATE`, `BENCHMARK_WEIGHT`, `MARKET_VALUE_USD` | `build_benchmark_holdings` |
| `FACT_BENCHMARK_PERFORMANCE` | Table | ベンチマークの MTD・QTD・YTD リターン | PK `BENCHMARKPERFID`; FK `BENCHMARKID`; `PERFORMANCEDATE`, `YTD_RETURN_PCT` | `build_fact_benchmark_performance` |
| `FACT_STRATEGY_PERFORMANCE` | Table | 月次ポートフォリオ AUM およびリターン | PK `STRATEGYPERFID`; FK `PORTFOLIOID`; `STRATEGY_AUM`, `STRATEGY_MTD_RETURN`, `STRATEGY_YTD_RETURN` | `build_fact_strategy_performance` |
| `V_PORTFOLIO_BENCHMARK_COMPARISON` | View | ポートフォリオ対ベンチマークのアクティブリターン | `PORTFOLIOID`, `BENCHMARKID`, `PERFORMANCEDATE`; `ACTIVE_MTD_RETURN`, `ACTIVE_YTD_RETURN`, `PORTFOLIO_AUM` | `build_portfolio_benchmark_comparison_view` |

### 2.3 リスク、コンプライアンス、執行、ポートフォリオモデリング

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `V_PORTFOLIO_RISK_METRICS` | View | ポートフォリオごとのボラティリティ・ドローダウン・シャープレシオ | `PORTFOLIOID`, `HOLDINGDATE`; `VOLATILITY_21D_ANN`, `CURRENTDRAWDOWN`, `SHARPE_21D_APPROX` | `build_portfolio_modelling_views` |
| `FACT_TRANSACTION_COSTS` | Table | スプレッド、出来高、マーケットインパクト | `SECURITYID`, `COST_DATE`; `BID_ASK_SPREAD_BPS`, `AVG_DAILY_VOLUME_M`, `MARKET_IMPACT_BPS_PER_1M` | `build_transaction_cost_data` |
| `FACT_PORTFOLIO_LIQUIDITY` | Table | キャッシュおよび流動性スコア | `PORTFOLIOID`, `LIQUIDITY_DATE`; `CASH_POSITION_USD`, `PORTFOLIO_LIQUIDITY_SCORE` | `build_liquidity_data` |
| `FACT_RISK_LIMITS` | Table | トラッキングエラー、VaR、集中度制限 | `PORTFOLIOID`, `LIMITS_DATE`; `TRACKING_ERROR_LIMIT_PCT`, `CURRENT_TRACKING_ERROR_PCT`, `VAR_LIMIT_1DAY_PCT` | `build_risk_budget_data` |
| `FACT_TRADING_CALENDAR` | Table | 決算、ブラックアウト、オプション満期イベント | `SECURITYID`, `EVENT_DATE`, `EVENT_TYPE`; `IS_BLACKOUT_PERIOD`, `EXPECTED_VIX_LEVEL` | `build_trading_calendar_data` |
| `FACT_TAX_IMPLICATIONS` | Table | 含み損益およびタックスロス・ハーベスティング判定 | `PORTFOLIOID`, `SECURITYID`, `TAX_DATE`; `UNREALIZED_GAIN_LOSS_USD`, `TAX_LOSS_HARVEST_OPPORTUNITY` | `build_tax_implications_data` |
| `FACT_COMPLIANCE_ALERTS` | Table | IPS および集中度違反アラート | PK `ALERTID`; FKs `PORTFOLIOID`, `SECURITYID`; `ALERTTYPE`, `ALERTSEVERITY`, `IPSLIMITVALUE`, `IPSCURRENTVALUE` | `build_fact_compliance_alerts` |
| `FACT_PRE_SCREENED_REPLACEMENTS` | Table | 事前スクリーニング済み代替候補銘柄 | `PORTFOLIOID`, `SECURITYID`, `SCREENDATE`; `REPLACEMENTRANK`, `ESG_GRADE`, `AI_GROWTH_SCORE` | `build_fact_pre_screened_replacements` |
| `FACT_MODEL_PORTFOLIO_WEIGHTS` | Table | モデルポートフォリオの目標ウェイト | PK `WEIGHTID`; FKs `MODELPORTFOLIOID`, `SECURITYID`; `TARGETWEIGHT`, `MINWEIGHT`, `MAXWEIGHT` | `build_fact_model_portfolio_weights` |
| `FACT_RISK_FACTORS` | Table | Fama-French 型ファクターリターン | PK `FACTORID`; `FACTORDATE`, `MKT_RF`, `SMB`, `HML`, `MOM` | `build_fact_risk_factors` |
| `FACT_EXPECTED_RETURNS` | Table | 証券ごとの資本市場前提（期待リターン） | PK `ESTIMATEID`; FK `SECURITYID`; `HORIZONMONTHS`, `EXPECTEDRETURN_ANNUALIZED`, `EXPECTEDRETURN_LOW`, `EXPECTEDRETURN_HIGH` | `build_fact_expected_returns` |
| `FACT_COVARIANCE_MATRIX` | Table | 証券ペアごとの共分散および相関 | PK `COVARIANCEID`; `SECURITYID_ROW`, `SECURITYID_COL`; `COVARIANCE_ANNUALIZED`, `CORRELATION` | `build_fact_covariance_matrix` |
| `FACT_BACKTEST_RESULTS` | Table | バックテスト出力用テーブル（空で作成） | PK `BACKTESTID`; FKs `MODELPORTFOLIOID`, `PORTFOLIOID`; `CUMULATIVERETURN`, `SHARPERATIO`, `MAXDRAWDOWN` | `build_fact_backtest_results` |
| `FACT_SIMULATION_RESULTS` | Table | モンテカルロ出力用テーブル（空で作成） | PK `SIMULATIONID`; FK `MODELPORTFOLIOID`; `PORTFOLIOVALUE`, `PERCENTILE_5`, `MEDIAN`, `PROBLOSS` | `build_fact_simulation_results` |
| `FACT_SCENARIO_SHOCKS` | Table | ストレスシナリオごとのファクターショック | FK `SCENARIO_ID`; `FACTOR_NAME`, `FACTOR_SHOCK`, `CONFIDENCE_LEVEL` | `build_attribution_tables` |
| `FACT_HISTORICAL_STRESS_PERIODS` | Table | ヒストリカルストレス期間 | PK `PERIOD_ID`; FK `LINKED_SCENARIO_ID`; `MARKET_RETURN`, `PEAK_VIX` | `build_attribution_tables` |
| `FACT_HIDDEN_FACTOR_EXPOSURES` | Table | トランスクリプト NLP 由来の AI・地政学エクスポージャー | `PORTFOLIOID`, `DATE`, `FACTOR_NAME`; `FACTOR_EXPOSURE`, `EXPLANATORY_POWER` | `build_hidden_factor_exposures` |
| `V_MACRO_REGIME` | View | 日次ボラティリティおよびマーケットレジーム | `DATE`; `VIX_CLOSE`, `SPX_RETURN`, `VOLATILITY_REGIME`, `MARKET_REGIME` | `build_attribution_tables` |
| `V_REGIME_TRANSITIONS` | View | レジーム転換日 | `TRANSITION_DATE`; `FROM_VOL_REGIME`, `TO_VOL_REGIME`, `DAYS_IN_PRIOR_REGIME` | `build_advanced_attribution_views` |

### 2.4 クライアントと資金フロー

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `FACT_CLIENT_FLOWS` | Table | クライアントの資金流入・解約 | PK `FLOWID`; FKs `CLIENTID`, `PORTFOLIOID`; `FLOWDATE`, `FLOWTYPE`, `FLOWAMOUNT` | `build_fact_client_flows` |
| `FACT_FUND_FLOWS` | Table | ポートフォリオごとのグロス・ネットフロー | PK `FUNDFLOWID`; FK `PORTFOLIOID`; `GROSSINFLOWS`, `GROSSOUTFLOWS`, `NETFLOWS` | `build_fact_fund_flows` |

### 2.5 アトリビューション

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `FACT_BRINSON_BY_SECTOR` | Table | セクター別 Brinson 効果 | `DATE`, `PORTFOLIOID`, `SECTOR`; `ALLOCATION_EFFECT`, `SELECTION_EFFECT`, `INTERACTION_EFFECT` | `build_attribution_tables` |
| `FACT_BRINSON_ATTRIBUTION` | Table | ポートフォリオ合計 Brinson 効果 | `DATE`, `PORTFOLIOID`; `ACTIVE_RETURN`, `ALLOCATION_EFFECT`, `SELECTION_EFFECT` | `build_attribution_tables` |
| `FACT_FACTOR_ATTRIBUTION` | Table | リターンへのファクター寄与 | `DATE`, `PORTFOLIOID`, `FACTOR_NAME`; `PORTFOLIO_FACTOR_EXPOSURE`, `FACTOR_RETURN`, `FACTOR_CONTRIBUTION` | `build_attribution_tables` |
| `FACT_BRINSON_ATTRIBUTION_DETAIL` | Table | グルーピング軸別の多階層 Brinson 分解 | `DATE`, `PORTFOLIOID`, `GROUPINGDIMENSION`, `GROUPINGVALUE`; `ALLOCATIONEFFECT`, `SELECTIONEFFECT`, `TOTALEFFECT` | `build_multi_level_attribution` |
| `FACT_CURRENCY_ATTRIBUTION` | Table | 現地通貨・為替・基準通貨リターン分解 | `DATE`, `PORTFOLIOID`, `SECURITYID`; `LOCALRETURN`, `FXRETURN`, `BASERETURN` | `build_currency_attribution` |
| `FACT_BRINSON_LINKED` | Table | 複数期間リンク型アトリビューション | `PERIODEND`, `PERIODTYPE`, `PORTFOLIOID`, `GROUPINGVALUE`; `LINKEDTOTALEFFECT`, `COMPOUNDEDACTIVERETURN`, `RECONCILIATIONGAP` | `build_attribution_linked` |
| `V_FACTOR_ROLLING_ANALYTICS` | View | ローリングファクター寄与およびドリフト | `DATE`, `PORTFOLIOID`, `FACTOR_NAME`; `ROLLING_3M_CONTRIBUTION`, `EXPOSURE_DRIFT_ZSCORE`, `MARKET_REGIME` | `build_advanced_attribution_views` |
| `V_ATTRIBUTION_ANOMALIES` | View | ドリフト、集中度、反転異常フラグ | `PORTFOLIOID`, `DATE`; `FACTOR_DRIFT_ALERT`, `CONCENTRATION_ALERT`, `ANOMALY_SEVERITY` | `build_advanced_attribution_views` |
| `V_CROSS_PORTFOLIO_ANALYTICS` | View | ポートフォリオ横断のアルファ持続性 | `PORTFOLIOID`; `AVG_ACTIVE_RETURN`, `ALPHA_PERSISTENCE`, `BEST_FACTOR_SOURCE` | `build_advanced_attribution_views` |

### 2.6 オペレーション（ミドルオフィス）

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `FACT_TRADE_SETTLEMENT` | Table | 決済ステータスおよびフェイル | PK `SETTLEMENTID`; FKs `TRADEID`, `PORTFOLIOID`, `SECURITYID`, `COUNTERPARTYID`, `CUSTODIANID`; `SETTLEMENTVALUE`, `STATUS` | `build_fact_trade_settlement` |
| `FACT_RECONCILIATION` | Table | 社内対カストディアンの照合差異 | PK `RECONCILIATIONID`; FKs `PORTFOLIOID`, `SECURITYID`; `BREAKTYPE`, `INTERNALVALUE`, `CUSTODIANVALUE`, `DIFFERENCE` | `build_fact_reconciliation` |
| `FACT_NAV_CALCULATION` | Table | 日次 NAV および承認ステータス | PK `NAVID`; FK `PORTFOLIOID`; `NAVPERSHARE`, `NETASSETS`, `ANOMALIESDETECTED` | `build_fact_nav_calculation` |
| `FACT_NAV_COMPONENTS` | Table | NAV 内訳 | PK `COMPONENTID`; FKs `NAVID`, `SECURITYID`; `COMPONENTVALUE`, `QUANTITY`, `PRICE` | `build_fact_nav_components` |
| `FACT_CORPORATE_ACTIONS` | Table | 配当、株式分割、その他コーポレートアクション | PK `ACTIONID`; FKs `SECURITYID`, `ISSUERID`; `ACTIONTYPE`, `EXDATE`, `IMPACTVALUE` | `build_fact_corporate_actions` |
| `FACT_CORPORATE_ACTION_IMPACT` | Table | 各アクションの各ポートフォリオへの影響 | PK `IMPACTID`; FKs `ACTIONID`, `PORTFOLIOID`, `SECURITYID`; `POSITIONBEFORE`, `POSITIONAFTER`, `CASHIMPACT` | `build_fact_corporate_action_impact` |
| `FACT_CASH_MOVEMENTS` | Table | 資金移動元帳 | PK `CASHMOVEMENTID`; FKs `PORTFOLIOID`, `COUNTERPARTYID`; `MOVEMENTTYPE`, `AMOUNT` | `build_fact_cash_movements` |
| `FACT_CASH_POSITIONS` | Table | カストディアン別キャッシュ残高 | PK `CASHPOSITIONID`; FKs `PORTFOLIOID`, `CUSTODIANID`; `OPENINGBALANCE`, `INFLOWS`, `OUTFLOWS`, `CLOSINGBALANCE` | `build_fact_cash_positions` |

### 2.7 プライベートエクイティ

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `DIM_PE_FUND` | Table | PE ファンド | PK `FUNDID`; `STRATEGY`, `VINTAGE`, `AUM_MM` | `build_dim_pe_fund` |
| `DIM_PORTFOLIO_COMPANY` | Table | PE 投資先企業 | PK `PORTFOLIOCOMPANYID`; FK `FUNDID`; `ACQUISITIONPRICE_MM`, `ENTRYEV_EBITDA`, `MOIC`, `IRR_PCT` | `build_dim_portfolio_company` |
| `DIM_DEAL_PIPELINE` | Table | PE ディールパイプライン | PK `DEALID`; FK `ISSUERID`; `DEALSTAGE`, `ENTERPRISEVALUE_MM`, `EV_EBITDA_MULTIPLE` | `build_dim_deal_pipeline` |
| `FACT_VALUE_CREATION_PLAN` | Table | バリュークリエーション施策 | PK `PLANID`; FK `PORTFOLIOCOMPANYID`; `BASELINEVALUE`, `TARGETVALUE`, `CURRENTVALUE`, `IMPACTEBITDA_MM` | `build_fact_value_creation_plan` |
| `FACT_BOARD_PACK_METRICS` | Table | 月次ボードパック財務指標 | PK `METRICID`; FK `PORTFOLIOCOMPANYID`; `REVENUE_MM`, `EBITDA_MM`, `LEVERAGERATIO`, `NRR_PCT` | `build_fact_board_pack_metrics` |
| `FACT_PORTFOLIO_COMPANY_KPI` | Table | 予算・前年比 KPI | PK `KPIID`; FK `PORTFOLIOCOMPANYID`; `KPINAME`, `ACTUALVALUE`, `BUDGETVALUE` | `build_fact_portfolio_company_kpi` |
| `PE_BOARD_PACKS_CORPUS` | Table | ボードパック文書 | PK `DOCUMENT_ID`; FK `PORTFOLIOCOMPANYID`; `DOCUMENT_TEXT`, `REPORTPERIOD` | `build_pe_board_packs_corpus` |
| `PE_DUE_DILIGENCE_CORPUS` | Table | デューデリジェンス文書 | PK `DOCUMENT_ID`; FK `DEALID`; `DOCUMENT_TEXT` | `build_pe_due_diligence_corpus` |
| `PE_EXPERT_NETWORK_CORPUS` | Table | エキスパートコール議事録 | PK `DOCUMENT_ID`; FKs `DEALID`, `PORTFOLIOCOMPANYID`; `EXPERTROLE`, `DOCUMENT_TEXT`, `CALLDATE` | `build_pe_expert_network_corpus` |

### 2.8 プライベートクレジット

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `DIM_CREDIT_FUND` | Table | クレジットファンド | PK `FUNDID`; `STRATEGY`, `VINTAGE`, `AUM_MM` | `build_dim_credit_fund` |
| `DIM_CREDIT_BORROWER` | Table | 借り手企業 | PK `BORROWERID`; FK `FUNDID`; `BORROWERNAME`, `SECTOR`, `SPONSOR`, `EBITDA_MM`, `CREDITRATING` | `build_dim_credit_borrower` |
| `DIM_CREDIT_FACILITY` | Table | ローンファシリティ | PK `FACILITYID`; FK `BORROWERID`; `COMMITMENT_MM`, `DRAWN_MM`, `SPREAD_BPS`, `MATURITYDATE` | `build_dim_credit_facility` |
| `FACT_CREDIT_COVENANT_TRACKING` | Table | 四半期コベナンツテスト | FKs `FACILITYID`, `BORROWERID`; `COVENANTTYPE`, `COVENANTTHRESHOLD`, `ACTUALVALUE`, `HEADROOM_PCT`, `BREACHFLAG` | `build_fact_credit_covenant_tracking` |
| `FACT_CREDIT_BORROWER_FINANCIALS` | Table | 四半期借り手財務データ | FK `BORROWERID`; `REPORTDATE`, `EBITDA_MM`, `TOTALLEVERAGE`, `INTERESTCOVERAGE`, `FREECASHFLOW_MM` | `build_fact_credit_borrower_financials` |
| `FACT_CREDIT_DEAL_PIPELINE` | Table | クレジットオリジネーションパイプライン | PK `DEALID`; `DEALSIZE_MM`, `SPREAD_BPS`, `EXPECTEDLEVERAGE`, `DEALSTAGE` | `build_fact_credit_deal_pipeline` |
| `CREDIT_AGREEMENTS_CORPUS` | Table | クレジット契約書 | PK `DOCUMENT_ID`; FK `FACILITYID`; `DOCUMENT_TEXT` | `build_credit_agreements_corpus` |
| `COMPLIANCE_CERTS_CORPUS` | Table | 四半期コンプライアンス証明書 | PK `DOCUMENT_ID`; FK `BORROWERID`; `REPORTPERIOD`, `DOCUMENT_TEXT` | `build_compliance_certs_corpus` |
| `IC_MEMOS_CORPUS` | Table | 投資委員会（IC）メモ | PK `DOCUMENT_ID`; FK `DEALID`; `DOCUMENT_TEXT` | `build_ic_memos_corpus` |

`build_credit_tables` は `MARKET_DATA.FACT_CREDIT_SECTOR_BENCHMARKS`（セクション3）も作成します。

### 2.9 リサーチ、ドキュメントコーパス、シグナル、インサイト

| オブジェクト | 種別 | 用途 | 主なカラム | ビルダー |
|---|---|---|---|---|
| `FACT_RECOMMENDATION` | Table | ビンテージ別ブローカーレーティング・目標株価 | PK `RECOMMENDATIONID`; FKs `ISSUERID`, `SECURITYID`; `VINTAGEDATE`, `BROKERNAME`, `FAIRVALUE`, `PRICETARGET`, `UPSIDEPCT`, `RATING` | `python/data/recommendations.py:build_fact_recommendation`（初回は `market_data.build_estimate_data` から呼出） |
| `FACT_RESEARCH_THESES` | Table | アナリスト投資テーゼ | PK `THESIS_ID`; FK `ISSUERID`; `RECOMMENDATION`, `CONVICTION`, `HEALTH_STATUS`, `ENTRY_PRICE`, `TARGET_PRICE` | `python/ai/thesis_tracker.py:setup_thesis_tracker` |
| `FACT_INSIDER_TRANSACTIONS` | Table | SEC Form 3/4/5 インサイダー取引 | PK `INSIDER_TX_ID`; FK `SECURITYID`; `CIK`, `TRANSACTION_SHARES`, `TRANSACTION_PRICE_PER_SHARE`, `PRIMARY_INSIDER_ROLE` | `python/data/market_data.py:build_fact_insider_transactions` |
| `FACT_INSTITUTIONAL_HOLDINGS` | Table | SEC 13F 機関投資家保有 | PK `HOLDING_ID`; FK `SECURITYID`; `INSTITUTION_NAME`, `MARKET_VALUE_USD`, `SHARES_HELD` | `python/data/market_data.py:build_fact_institutional_holdings` |
| `PDF_INTERNAL_CORPUS` | Table | チャンク済み社内 PDF（リサーチ、メモ、ポリシー、IPS） | PK (`DOCUMENT_ID`, `CHUNK_INDEX`); `DOCUMENT_TYPE`, `TICKER`, `DOCUMENT_TEXT`, `PUBLISH_DATE` | `python/data/pipelines.py:create_pdf_pipeline` |
| `PDF_EXTERNAL_CORPUS` | Table | チャンク済み社外 PDF（ブローカーリサーチ、プレスリリース、NGOレポート） | `PDF_INTERNAL_CORPUS` と同様 | `python/data/pipelines.py:create_pdf_pipeline` |
| `PDF_REGULATORY_CORPUS` | Table | チャンク済み規制 PDF | (`DOCUMENT_ID`, `CHUNK_INDEX`); `REGULATION_ID`, `REGULATORY_BODY`, `JURISDICTION` | `python/data/pipelines.py:create_regulatory_pdf_pipeline` |
| `COMPANY_EVENT_TRANSCRIPTS_CORPUS` | Table | 話者付与済み決算説明会チャンク | `DOCUMENT_ID`, `SEGMENT_INDEX`, `CHUNK_INDEX`; FKs `SECURITYID`, `ISSUERID`; `SPEAKER_NAME`, `SPEAKER_ROLE`, `DOCUMENT_TEXT` | `python/data/pipelines.py:create_transcripts_pipeline` |
| `FACT_SIGNALS` | Table | 抽出済み投資シグナル | PK `SIGNAL_ID`; `ENTITY_ID`, `SIGNAL_TYPE`, `URGENCY`, `CONFIDENCE`, `EXPOSED_AUM_USD`, `IMPACT_ESTIMATE_BPS` | `python/ai/signal_store.py:create_fact_signals` |
| `FACT_PROACTIVE_INSIGHTS` | Table | エージェント生成ブリーフィング | PK `INSIGHTID`; FK `PORTFOLIOID`; `INSIGHTTYPE`, `AGENTNAME`, `AGENTRESPONSETEXT`, `SEVERITY`, `EXPIRESAT` | `python/ai/proactive_insights.py:create_proactive_insights_tables` |
| `FACT_PROACTIVE_ALERTS` | Table | インサイトから昇格したアラート | PK `ALERTID`; FK `PORTFOLIOID`; `ALERTTYPE`, `SEVERITY`, `ISACKNOWLEDGED` | `python/ai/proactive_insights.py:create_proactive_insights_tables` |
| `FACT_EARNINGS_INSIGHTS` | Table | AI 生成の決算説明会インサイト | PK `INSIGHT_ID`; FK `ISSUERID`; `TRANSCRIPT_DATE`, `FISCAL_PERIOD`, `INSIGHT_TEXT` | `python/ai/earnings_insights.py:seed_earnings_insights` |

---

## 3. MARKET_DATA スキーマ

`structured.py` と明記されたもの以外のビルダーは `python/data/market_data.py` にあります。ソース列は `data/reference_data/data_sources.yaml` 内のマーケットプレイステーブル名を示し、「synthetic」は設定からの合成データを意味します。

| オブジェクト | 用途 | 主なカラム | ソース | ビルダー |
|---|---|---|---|---|
| `FACT_STOCK_PRICES` | 日次 OHLCV 価格（ビルドの日付アンカー） | PK `PRICE_ID`; FKs `SECURITYID`, `ISSUERID`; `PRICE_DATE`, `PRICE_CLOSE`, `VOLUME` | `STOCK_PRICE_TIMESERIES` | `build_price_anchor` |
| `FACT_SEC_FINANCIALS` | 四半期・通期ファンダメンタルズ | PK `FINANCIAL_ID`; FK `ISSUERID`; `PERIOD_END_DATE`, `REVENUE`, `NET_INCOME`, `EPS_DILUTED`, `FREE_CASH_FLOW` | `SEC_CORPORATE_REPORT_ATTRIBUTES` | `build_real_sec_financials` |
| `FACT_SEC_SEGMENTS` | セグメント・地域別売上 | PK `SEGMENT_ID`; FK `ISSUERID`; `GEOGRAPHY`, `BUSINESS_SEGMENT`, `SEGMENT_REVENUE`, `AI_REVENUE_FLAG` | `SEC_METRICS_TIMESERIES` | `build_sec_segments` |
| `DIM_GEO_RISK_CLASSIFICATION` | 地域別リスクティア | `GEOGRAPHY`; `RISK_TIER`, `RISK_WEIGHT` | `FACT_SEC_SEGMENTS` | `build_geo_risk_classification` |
| `FACT_SEC_FILING_TEXT` | チャンク済み SEC 提出書類テキスト | PK `FILING_TEXT_ID`; FK `ISSUERID`; `FILING_TYPE`, `FISCAL_YEAR`, `FILING_TEXT`, `CHUNK_INDEX` | `SEC_REPORT_TEXT_ATTRIBUTES`（`RAW.SEC_FILING_TEXT_RAW` 経由） | `pipelines.py:create_sec_filings_pipeline` |
| `FACT_DIVIDENDS` | 配当宣言 | PK `DIVIDEND_ID`; FKs `ISSUERID`, `SECURITYID`; `EX_DATE`, `DIVIDEND_PER_SHARE` | `SEC_REPORT_TEXT_ATTRIBUTES`（`AI_EXTRACT`）、合成フォールバック | `build_fact_dividends` |
| `FACT_POLICY_RATES` | 中央銀行政策金利 | PK `RATE_ID`; `DATE`, `COUNTRY`, `POLICY_RATE` | BIS 時系列 | `build_fact_policy_rates` |
| `FACT_FX_RATES` | 日次為替レート | PK `FX_RATE_ID`; `DATE`, `BASE_CURRENCY_ID`, `QUOTE_CURRENCY_ID`, `FX_RATE` | `FX_RATES_TIMESERIES` | `build_fact_fx_rates` |
| `FACT_ECONOMIC_INDICATORS` | マクロ経済指標 | PK `INDICATOR_ID`; `DATE`, `COUNTRY`, `INDICATOR_NAME`, `VALUE` | 金融経済指標時系列 | `build_fact_economic_indicators` |
| `FACT_TREASURY_YIELDS` | 米国債イールドカーブ | PK `YIELD_ID`; `DATE`, `MATURITY_CODE`, `MATURITY_YEARS`, `YIELD_PCT` | `US_TREASURY_TIMESERIES` | `build_fact_treasury_yields` |
| `FACT_COUNTRY_EMISSIONS` | 国別温室効果ガス排出量 | PK `EMISSION_ID`; `COUNTRY_ISO3`, `EMISSION_YEAR`, `SECTOR`, `EMISSIONS_MT_CO2E` | `CLIMATE_WATCH_TIMESERIES` | `build_fact_country_emissions` |
| `FACT_SOVEREIGN_FISCAL_OUTLOOK` | 予測を含む IMF 財政指標 | PK `SOVEREIGN_FISCAL_ID`; `COUNTRY_ISO3`, `FISCAL_YEAR`, `MEASURE_NAME`, `VALUE_PCT_GDP`, `IS_FORECAST` | IMF 時系列 | `build_fact_sovereign_fiscal_outlook` |
| `FACT_EXECUTIVE_COMPENSATION` | 委任状説明書由来の役員報酬 | PK `EXEC_COMP_ID`; FK `ISSUERID`; `EXECUTIVE_NAME`, `SALARY`, `STOCK_AWARDS`, `TOTAL_COMPENSATION` | `SEC_14A_ATTRIBUTES` | `build_fact_executive_compensation` |
| `DIM_BROKER` | ブローカー | PK `BROKER_ID`; `BROKER_NAME`, `BROKER_TYPE` | synthetic | `build_reference_tables` |
| `DIM_ANALYST` | セルサイドアナリスト | PK `ANALYST_ID`; FK `BROKER_ID`; `SECTOR_COVERAGE` | synthetic | `build_broker_analyst_data` |
| `FACT_ANALYST_COVERAGE` | アナリスト・発行体カバレッジ | PK `COVERAGE_ID`; FKs `ISSUERID`, `ANALYST_ID`, `BROKER_ID`; `COVERAGE_START_DATE`, `IS_ACTIVE` | synthetic | `build_broker_analyst_data` |
| `FACT_ESTIMATE_CONSENSUS` | コンセンサス予想 | PK `CONSENSUS_ID`; FK `ISSUERID`; `ESTIMATE_YEAR`, `DATA_ITEM_ID`, `CONSENSUS_MEAN`, `NUM_ESTIMATES` | `FACT_SEC_FINANCIALS` | `build_estimate_data` |
| `FACT_ESTIMATE_DATA` | 個別アナリスト予想および目標株価 | PK `ESTIMATE_ID`; FKs `ISSUERID`, `ANALYST_ID`, `BROKER_ID`; `DATA_ITEM_ID`, `DATA_VALUE` | `CURATED.FACT_RECOMMENDATION` | `build_estimate_data` |
| `FACT_TRANSCRIPT_NLP_SCORES` | トランスクリプト由来の AI 露出・地政学リスクスコア | FKs `ISSUERID`, `SECURITYID`; `FISCAL_YEAR`, `FISCAL_QUARTER`, `AI_EXPOSURE_SCORE`, `GEO_RISK_SCORE` | `CURATED.COMPANY_EVENT_TRANSCRIPTS_CORPUS` | `build_transcript_nlp_scores` |
| `FACT_CREDIT_SECTOR_BENCHMARKS` | セクター別クレジットスプレッド・レバレッジ・デフォルト率 | PK `BENCHMARKID`; `SECTOR`, `REPORTDATE`, `AVGSPREAD_BPS`, `MEDIANLEVERAGE`, `DEFAULTRATE_PCT` | synthetic | `build_fact_credit_sector_benchmarks` |
| `DIM_BENCHMARKS` | ETF プロキシベンチマーク参照 | PK `BENCHMARK_ID`; `BENCHMARK_NAME`, `BENCHMARK_CODE` | config | `structured.py:build_attribution_market_data` |
| `FACT_BENCHMARK_RETURNS` | ETF 価格からの日次ベンチマークリターン | `DATE`, `BENCHMARK_ID`; `BENCHMARK_CODE`, `DAILY_RETURN` | `STOCK_PRICE_TIMESERIES` | `structured.py:build_attribution_market_data` |
| `FACT_BENCHMARK_SECTOR_WEIGHTS` | セクター別ベンチマークウェイト | `DATE`, `BENCHMARK_ID`, `SECTOR`; `BENCHMARK_WEIGHT` | config | `structured.py:build_attribution_market_data` |
| `FACT_VIX_DAILY` | VIX プロキシ | `DATE`; `VIX_CLOSE`, `VIX_HIGH`, `VIX_LOW` | `STOCK_PRICE_TIMESERIES` | `structured.py:build_attribution_market_data` |
| `FACT_SECTOR_RETURNS` | セクター ETF からの日次セクターリターン | `DATE`, `SECTOR`; `SECTOR_RETURN` | `STOCK_PRICE_TIMESERIES` | `structured.py:build_attribution_market_data` |

`MARKET_DATA` 内のすべてのオブジェクトはテーブルです。

---

## 4. RAW スキーマ

特記なき場合、ビルダーは `python/data/pipelines.py` にあります。パイプラインのフローは [`docs/data_lineage.md`](data_lineage.md#4-ドキュメントパイプライン) を参照してください。

| オブジェクト | 種別 | 用途 |
|---|---|---|
| `PDF_INTERNAL_STAGE`, `PDF_EXTERNAL_STAGE`, `PDF_REGULATORY_STAGE` | Stage | 生成 PDF および規制 PDF（ディレクトリテーブル有効） |
| `PDF_INTERNAL_STREAM`, `PDF_EXTERNAL_STREAM`, `PDF_REGULATORY_STREAM` | Stream | 各 PDF ステージの新規ファイル検知 |
| `PDF_INTERNAL_RAW`, `PDF_EXTERNAL_RAW`, `PDF_REGULATORY_RAW` | Table | パース済み PDF: `FILE_PATH`, `DOC_TYPE`, `PARSED_JSON`, `EXTRACTED_TEXT`, `TOKEN_COUNT`, `PARSE_STATUS` |
| `REGULATION_LOOKUP` | Table | 規制チャンクに結合する規制メタデータ |
| `PDF_INTERNAL_PARSE`, `PDF_EXTERNAL_PARSE`, `PDF_REGULATORY_PARSE` | Task | `AI_PARSE_DOCUMENT` で RAW テーブルへ格納 |
| `PDF_INTERNAL_CHUNK`, `PDF_EXTERNAL_CHUNK`, `PDF_REGULATORY_CHUNK` | Task | チャンク化、発行体紐付け、コーパスへマージ |
| `COMPANY_EVENT_TRANSCRIPTS_RAW` | Table | マーケットプレイスからロードした決算説明会トランスクリプト（`python/data/transcripts.py:load_raw_table`） |
| `COMP_EVENT_SPEAKER_MAPPING` | Table | `AI_COMPLETE` で識別した話者名・役職 |
| `TRANSCRIPTS_SPEAKER_STREAM`, `TRANSCRIPTS_CORPUS_STREAM` | Stream | `COMPANY_EVENT_TRANSCRIPTS_RAW` の変更検知 |
| `TRANSCRIPTS_PIPELINE_ROOT`, `TRANSCRIPTS_SPEAKER_MAPPING`, `TRANSCRIPTS_CORPUS_BUILD` | Task | トランスクリプトタスクグラフ |
| `SEC_FILING_TEXT_RAW` | Table | マーケットプレイスからロードした SEC 提出書類テキスト（`load_sec_filings_raw`） |
| `SEC_FILINGS_RAW_STREAM` | Stream | `SEC_FILING_TEXT_RAW` の変更検知 |
| `SEC_FILINGS_PIPELINE_ROOT`, `SEC_FILINGS_CHUNK` | Task | SEC 提出書類タスクグラフ |
| `DOCUMENT_VINTAGE_LOG` | Table | 生成ドキュメントビンテージごとに1行: PK (`DOC_TYPE`, `ENTITY_ID`, `VINTAGE_DATE`)（`python/data/cadence.py`） |

ビルドは各グラフを1回実行し、すべてのパイプラインタスクを一時停止状態にします。週次リフレッシュはルート（パース）タスクを停止したまま子タスクのみ再開し、ルートに `EXECUTE TASK` を発行してグラフ全体を実行します（ルートが停止しているためスケジュール自動起動は発生しません）。

---

## 5. ML スキーマ

`SAM_DEMO.ML` は Feature Store と Model Registry の両方を兼ねます。特記なき場合、ビルダーは `python/ai/tools/ml_models.py`、設定は `python/config.py` の `ML_CONFIG` にあります。

### 5.1 特徴量およびラベルビュー

| オブジェクト | 種別 | 用途 | 主なカラム |
|---|---|---|---|
| `V_REGIME_FEATURES` | View | 日次マーケット特徴量（20・60営業日ウィンドウ） | `DATE`; `VIX_LEVEL`, `VIX_20D_MA`, `REALISED_VOL_20D`, `REALISED_VOL_60D`, `MOMENTUM_20D`, `MOMENTUM_60D`, `SECTOR_DISPERSION`, `VOL_RISK_PREMIUM` |
| `V_CREDIT_RISK_FEATURES` | View | 四半期末レジーム付きの四半期借り手特徴量 | `BORROWERID`, `QUARTER_DATE`; `TOTALLEVERAGE`, `NETLEVERAGE`, `INTERESTCOVERAGE`, `FIXEDCHARGECOVERAGE`, `EBITDA_MARGIN`, `FCF_MARGIN`, `AVG_COVENANT_HEADROOM`, `MIN_COVENANT_HEADROOM`, `BREACH_COUNT`, `RATING_ORDINAL`, `REGIME_ORDINAL` |
| `V_CREDIT_RISK_LABELS` | View | 学習スパインおよびラベル | `BORROWERID`, `QUARTER_DATE`; `NEXT_QUARTER_STRESS`（翌四半期の違反または最小ヘッドルーム 5% 未満） |

### 5.2 Feature Store

| オブジェクト | 種別 | 詳細 |
|---|---|---|
| `MARKET` | Entity | 結合キー `MARKET_ID`（定数 `GLOBAL`） |
| `BORROWER` | Entity | 結合キー `BORROWERID` |
| `REGIME_FEATURES` / `BUILD` | External feature view | `V_REGIME_FEATURES` 上、タイムスタンプ `DATE`、物理ビュー `"REGIME_FEATURES$BUILD"` |
| `CREDIT_RISK_FEATURES` / `BUILD` | External feature view | `V_CREDIT_RISK_FEATURES` 上、タイムスタンプ `QUARTER_DATE`、物理ビュー `"CREDIT_RISK_FEATURES$BUILD"` |
| `REGIME_TRAINING_DS` / `BUILD_<timestamp>` | Dataset | レジームモデル用ポイントインタイム学習データセット |
| `CREDIT_RISK_TRAINING_DS` / `BUILD_<timestamp>` | Dataset | ラベルスパインからのポイントインタイム学習データセット |

### 5.3 モデル

| モデル | アルゴリズム | バージョンとエイリアス | ビルドで使用する推論 |
|---|---|---|---|
| `MARKET_REGIME_GMM` | カスタムモデル: `StandardScaler` + `GaussianMixture`（3コンポーネント、クラスタ→ラベル対応付け込み） | `BUILD_<timestamp>`; エイリアス `PRODUCTION`、デフォルトバージョン | `PREDICT` |
| `CREDIT_RISK_XGBOOST` | `XGBClassifier`（時系列交差検証、説明可能性有効） | `BUILD_<timestamp>`; エイリアス `PRODUCTION`、デフォルトバージョン | `PREDICT_PROBA`, `EXPLAIN` |

### 5.4 モデル出力テーブル

| オブジェクト | 用途 | 主なカラム | ビルダー |
|---|---|---|---|
| `FACT_REGIME_PREDICTIONS` | 日次レジーム分類 | `DATE`; `REGIME_LABEL` (`RISK_ON`, `TRANSITIONAL`, `RISK_OFF`), `REGIME_PROBABILITY`, `CLUSTER_0_PROB`, `CLUSTER_1_PROB`, `CLUSTER_2_PROB`, `MODEL_VERSION`, `SCORED_AT` | `score_regime` |
| `FACT_CREDIT_RISK_SCORES` | 借り手・四半期別の翌四半期ストレス確率 | `BORROWER_ID`, `QUARTER_DATE`; `PD_SCORE`, `RISK_RATING`（0.1未満 `LOW_RISK`、0.2未満 `MODERATE`、0.5未満 `ELEVATED`、それ以外 `HIGH_RISK`）, `SHAP_TOP_FEATURES`, `MODEL_VERSION` | `score_credit_risk` |
| `FACT_CREDIT_SHAP_EXPLANATIONS` | 特徴量ごとの SHAP 値 | `BORROWER_ID`, `QUARTER_DATE`, `FEATURE_NAME`; `SHAP_VALUE`, `FEATURE_VALUE` | `score_credit_risk` |
| `FACT_FACTOR_SCORES` | 銘柄別の月次ファクタースコア | `TICKER`, `MONTH_DATE`; `MOMENTUM_SCORE`, `VALUE_SCORE`, `QUALITY_SCORE`, `GROWTH_SCORE`, ... | `python/ai/tools/factor_engine.py` が空で作成、`factor_discovery` ノートブックで投入 |
| `FACT_ML_FACTOR_PREDICTIONS` | 予測月次リターン | `TICKER`, `MONTH_DATE`; `PREDICTED_RETURN`, `SHAP_TOP_FEATURE`, `MODEL_VERSION` | 空で作成、`factor_discovery` ノートブックで投入 |
| `FACT_FACTOR_RETURNS` | クロスセクションファクターリターンおよび t 統計量 | `MONTH_DATE`; `<FACTOR>_RETURN`, `<FACTOR>_TSTAT`, `R_SQUARED` | `factor_engine.populate_factor_returns`（`FACT_FACTOR_SCORES` にデータがある場合のみ） |
| `FACT_OPTIMAL_PORTFOLIO` | 予測リターンに基づく最適化ウェイト | `TICKER`, `MONTH_DATE`; `WEIGHT`, `EXPECTED_RETURN`, `RISK_CONTRIBUTION` | `factor_engine.populate_optimal_portfolio`（`FACT_ML_FACTOR_PREDICTIONS` にデータがある場合のみ） |

そのため、`SAM_FACTOR_MODEL_VIEW` は `factor_discovery` ノートブックの実行後に初めて行を返します。`ML.TMP_CREDIT_SHAP_STAGING` はスコアリング中に使用される一時テーブルです。

`ML` スキーマに現れ得るその他オブジェクト:

- `_FEATURE_STORE_METADATA` および `SNOWML_SNAPSHOT_STATUS` は Snowflake Feature Store / Model Registry が管理します。
- `STG_FACTOR_MONTHLY_PRICES`, `STG_FACTOR_MARKET_FEATURES_RAW`, `STG_FACTOR_FUNDAMENTAL_FEATURES_RAW`, `STG_FACTOR_FORWARD_RETURNS`, `STG_FACTOR_PREDICTION_BASE` は、ノートブックの代わりに任意の SQL でファクターテーブルを投入する場合にのみ作成されるステージングテーブルであり、通常ビルドでは作成されません。

---

## 6. AI スキーマ

セマンティックビュー、検索サービス、ツール、エージェントの接続関係は [`docs/data_lineage.md`](data_lineage.md#5-aiレイヤー) を参照してください。物理オブジェクトは以下の通りです:

| オブジェクト | 種別 | 作成元 |
|---|---|---|
| 17個の `SAM_*_VIEW` オブジェクト | セマンティックビュー | `python/ai/semantic_views.py`（`python/ai/semantic_view_definitions/*.yaml` から生成） |
| 12個の `SAM_*` サービス | Cortex Search サービス | `python/ai/cortex_search.py` |
| 8体の `AM_*` エージェント | エージェント | `python/ai/agents/` |
| `EXPLAIN_DATA_ORIGIN`, `GENERATE_PDF_REPORT`, `RUN_MONTE_CARLO_TOOL`, `RUN_BACKTEST_TOOL`, `RUN_ATTRIBUTION_TOOL`, `RUN_STRESS_BACKTEST_TOOL`, `RUN_SCENARIO_SENSITIVITY_TOOL`, `RUN_COUNTERFACTUAL_ANALYSIS`, `SP_UPSERT_RESEARCH_THESIS`, `PREDICT_BORROWER_PD` | プロシージャ | `python/ai/tools/`, `python/ai/thesis_tracker.py` |
| `MA_SIMULATION_TOOL`, `MA_SIMULATION_ENGINE`, `NORM_PPF`, `SIMULATE_PATH`, `SIMULATE_PATH_BATCH` | 関数 | `python/ai/tools/ma_simulation.py`, `python/ai/tools/monte_carlo.py` |
| `TOOL_RUN_PORTFOLIOS`, `TOOL_BACKTEST_RUNS`, `TOOL_BACKTEST_TIMESERIES`, `TOOL_SIMULATION_RUNS`, `TOOL_SIMULATION_PATHS`, `TOOL_SIMULATION_TERMINAL_VALUES` | テーブル | `python/ai/tools/tool_run_tables.py` |
| `PORTFOLIO_SUGGESTIONS`, `PORTFOLIO_SUGGESTION_HOLDINGS`, `PORTFOLIO_SUGGESTION_BACKTEST`, `PORTFOLIO_SUGGESTION_BACKTEST_TIMESERIES`, `PORTFOLIO_SUGGESTION_SIMULATION`, `PORTFOLIO_SUGGESTION_SIMULATION_PATHS` | テーブル | `python/ai/tools/suggestion_tables.py` |
| `EVAL_DATASET_AM_PORTFOLIO_MANAGEMENT_COPILOT`, `EVAL_DATASET_AM_RESEARCH_COPILOT` | テーブル | `python/ai/evaluations.py`（`data/reference_data/evaluations.yaml` に質問があるエージェントごと） |
| `SKILL_STAGE`, `PDF_REPORTS`, `CODE_BUNDLE_STAGE` | ステージ | `pipelines.py:upload_skills_to_stage`, `tools/pdf_report.py`, `automation.py` |
| `DAILY_ATTRIBUTION_BRIEFING`, `ANOMALY_ALERT_CHECK`, `ANOMALY_ALERT_PROMOTE`, `POSITION_CHANGE_INSIGHT`, `MORNING_BRIEFING_TASK` | タスク（一時停止） | `python/ai/proactive_insights.py` |
| `POSITION_CHANGE_STREAM` | `CURATED.FACT_POSITION_DAILY_ABOR` 上のストリーム | `python/ai/proactive_insights.py` |
| `WEEKLY_REFRESH_TASK` | タスク（稼働） | `python/data/automation.py` |
| `SAM_BUILD_BUNDLE`, `SAM_WEEKLY_BUNDLE` | Code Bundle | `scripts/setup.sql`, `python/data/automation.py` |

---

## 7. 主なリレーションシップ

```mermaid
erDiagram
    DIM_ISSUER ||--o{ DIM_SECURITY : ISSUERID
    DIM_ISSUER ||--o{ DIM_SUPPLY_CHAIN_RELATIONSHIPS : COMPANY_ISSUERID
    DIM_BENCHMARK ||--o{ DIM_PORTFOLIO : BENCHMARKID
    DIM_PORTFOLIO ||--o{ FACT_TRANSACTION : PORTFOLIOID
    DIM_SECURITY ||--o{ FACT_TRANSACTION : SECURITYID
    DIM_PORTFOLIO ||--o{ FACT_POSITION_DAILY_ABOR : PORTFOLIOID
    DIM_SECURITY ||--o{ FACT_POSITION_DAILY_ABOR : SECURITYID
    DIM_SECURITY ||--o{ FACT_STOCK_PRICES : SECURITYID
    DIM_BENCHMARK ||--o{ FACT_BENCHMARK_HOLDINGS : BENCHMARKID
    DIM_PORTFOLIO ||--|| DIM_PORTFOLIO_IPS : PORTFOLIOID
    DIM_CLIENT ||--o{ FACT_CLIENT_FLOWS : CLIENTID
    DIM_PORTFOLIO ||--o{ FACT_CLIENT_FLOWS : PORTFOLIOID
    DIM_ISSUER ||--o{ FACT_SEC_FINANCIALS : ISSUERID
    DIM_ISSUER ||--o{ FACT_RECOMMENDATION : ISSUERID
    DIM_PE_FUND ||--o{ DIM_PORTFOLIO_COMPANY : FUNDID
    DIM_PORTFOLIO_COMPANY ||--o{ FACT_PORTFOLIO_COMPANY_KPI : PORTFOLIOCOMPANYID
    DIM_CREDIT_FUND ||--o{ DIM_CREDIT_BORROWER : FUNDID
    DIM_CREDIT_BORROWER ||--o{ DIM_CREDIT_FACILITY : BORROWERID
    DIM_CREDIT_FACILITY ||--o{ FACT_CREDIT_COVENANT_TRACKING : FACILITYID
    DIM_CREDIT_BORROWER ||--o{ FACT_CREDIT_BORROWER_FINANCIALS : BORROWERID
    DIM_CREDIT_BORROWER ||--o{ FACT_CREDIT_RISK_SCORES : BORROWER_ID
```

- すべての証券はちょうど1つの発行体に属し、発行体レベルのデータ（SEC 財務諸表、推奨、トランスクリプト）は `DIM_SECURITY.ISSUERID` を経由して保有残高に結合されます。
- ポジションは `FACT_TRANSACTION` から導出され、独立して生成されることはありません。
- ドキュメントコーパスは企業に関する文書に `TICKER`、`ISSUERID`、または `SECURITYID` を保持し、プライベートマーケットコーパスはディール・企業・ファシリティ・借り手のキーを保持します。
- ML 出力テーブルでは借り手キーに `BORROWER_ID`（アンダースコア付き）を使用します。

---

## 8. デモユニバース

以下の件数は設定ファイルで定義されており、ライブデータから算出したものではありません。

| エンティティ | 件数 | 定義元 |
|---|---|---|
| 発行体・証券 | 503（コア 13、主要 34、追加 30、サプライチェーン 2、拡張 424） | `python/config.py` の `DEMO_COMPANIES`（`data/reference_data/companies.yaml` 由来） |
| ポートフォリオ | 11 | `python/config.py` の `PORTFOLIOS` |
| ベンチマーク | 3（S&P 500、MSCI ACWI、Nasdaq 100） | `python/config.py` の `BENCHMARKS` |
| クライアント | 75（うち13は記名デモクライアント） | `data/reference_data/distributions.yaml`, `python/config.py` の `DEMO_CLIENTS` |
| PE ファンド / 投資先企業 / パイプラインディール | 4 / 6 / 10 | `python/data/structured.py` の `PE_FUNDS`, `PE_PORTFOLIO_COMPANIES`, `PE_DEAL_PIPELINE` |
| クレジットファンド / 借り手 / ファシリティ / パイプラインディール | 3 / 15 / 20 / 10 | `python/data/structured.py` の `CREDIT_FUNDS`, `CREDIT_BORROWERS`, `CREDIT_FACILITIES`, `CREDIT_DEAL_PIPELINE` |
| ヒストリカル期間 | 5年 | `python/config.py` の `YEARS_OF_HISTORY` |

ポートフォリオ一覧: SAM Technology & Infrastructure, SAM Global Flagship Multi-Asset, SAM ESG Leaders Global Equity, SAM US Core Equity, SAM Renewable & Climate Solutions, SAM Sustainable Global Equity, SAM AI & Digital Innovation, SAM Global Balanced 60/40, SAM Tech Disruptors Equity, SAM US Value Equity, SAM Multi-Asset Income。

---

## 9. データ品質チェック

`python/data/structured.py` の `validate_data_quality` がキュレートテーブル構築後に実行され、以下の場合に警告を出力します:

- 最新保有日におけるポートフォリオウェイトの合計が 100% にならない場合
- `DIM_SECURITY` 内の証券に `TICKER` が欠落している場合

---

## 関連ドキュメント

- [`docs/data_lineage.md`](data_lineage.md) - データフロー、依存関係、週次リフレッシュ
