-- Copyright 2026 Snowflake Inc.
-- SPDX-License-Identifier: Apache-2.0
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--      http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.
--
-- Created by Mats Stellwall, Snowflake, and Snowflake CoCo

-- ============================================================================
-- SAM Demo — フルセットアップ（インフラストラクチャ + ビルド）
-- ============================================================================
--
-- このスクリプトを一度だけ実行してデモ全体を構築します:
--   1. ウェアハウス、データベース、スキーマ、ロール、権限、コンピュートプールを
--      作成し、Cortex機能を有効化（Section 1〜8）
--   2. ビルド用 Code Bundle を作成・実行（Section 9）し、データ、セマンティックビュー、
--      Cortex Search サービス、エージェント、スキルを生成
--
-- 開始前の前提条件:
--   Projects > Workspaces からこのGitリポジトリの Snowflake Workspace を作成し、
--   すぐ下の $ws_name にワークスペース名を設定してください。
--   Repository URL: https://github.com/sfc-gh-kmotokubota/sfguide-agentic-ai-for-asset-management-ja.git
--   編集が必要なのは $ws_name のみです（スクリプト先頭に配置されているため、
--   そのまま上から一括実行できます）。
--
-- ビルドはここからインストール・実行されるため、手動の pip install、カーネル再起動、
-- 「Run」クリックは不要です。
--
-- 必要ロール: ACCOUNTADMIN
-- ============================================================================

USE ROLE ACCOUNTADMIN;

-- クエリタグを設定（追跡用）
ALTER SESSION SET query_tag = '{"origin":"sf_sit-is","name":"agentic_ai_for_asset_management","version":{"major":2,"minor":0},"attributes":{"is_quickstart":1,"source":"sql"}}';

-- ============================================================================
-- SECTION 0: 設定 — 変更が必要な唯一の値
-- ============================================================================
-- このリポジトリから作成した Workspace 名を指定します。Section 9 でこの
-- Workspace から Code Bundle をビルドします。
--
-- 既存ワークスペース名と配置先の確認コマンド:
--     SHOW WORKSPACES IN ACCOUNT;

SET ws_name = 'SAM_DEMO_WORKSPACE';

-- Git連携ワークスペースは個人データベース USER$<your_user>.PUBLIC に作成されます。
-- SHOW WORKSPACES IN ACCOUNT で別のデータベース／スキーマに表示される場合は、
-- 以下の式を該当パスに置き換えてください（例）:
--   SET bundle_src = 'snow://workspace/"MY_DB"."MY_SCHEMA"."MY_WS"/versions/live';
SET bundle_src = 'snow://workspace/"USER$' || CURRENT_USER() || '"."PUBLIC"."' || $ws_name || '"/versions/live';

-- ============================================================================
-- SECTION 1: ウェアハウス
-- ============================================================================

CREATE WAREHOUSE IF NOT EXISTS SAM_DEMO_EXECUTION_WH
    WAREHOUSE_SIZE = 'LARGE'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = FALSE
    COMMENT = 'SAMデモ データ生成・エージェント実行用ウェアハウス';

CREATE WAREHOUSE IF NOT EXISTS SAM_DEMO_CORTEX_WH
    WAREHOUSE_SIZE = 'MEDIUM'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = FALSE
    COMMENT = 'SAMデモ Cortex Searchサービス用ウェアハウス';

USE WAREHOUSE SAM_DEMO_EXECUTION_WH;

-- ============================================================================
-- SECTION 2: マーケットプレイスデータ（Snowflake Public Data - 無料）
-- ============================================================================

-- 財務データ共有を自動インストール（14,000以上の証券、SEC提出書類など）
CALL SYSTEM$REQUEST_LISTING_AND_WAIT('GZTSZ290BV255');
CALL SYSTEM$ACCEPT_LEGAL_TERMS('DATA_EXCHANGE_LISTING', 'GZTSZ290BV255');
CREATE DATABASE IF NOT EXISTS SNOWFLAKE_PUBLIC_DATA_FREE FROM LISTING 'GZTSZ290BV255';

-- ============================================================================
-- SECTION 3: データベースとスキーマ
-- ============================================================================

CREATE DATABASE IF NOT EXISTS SAM_DEMO
    COMMENT = 'Simulated Asset Management (SAM) - エージェント型AIデモデータベース';

CREATE SCHEMA IF NOT EXISTS SAM_DEMO.RAW
    COMMENT = '生データレイヤー - 外部データと未処理ドキュメント';

CREATE SCHEMA IF NOT EXISTS SAM_DEMO.CURATED
    COMMENT = 'キュレートデータレイヤー - クリーンで検証済みのビジネスデータ';

CREATE SCHEMA IF NOT EXISTS SAM_DEMO.AI
    COMMENT = 'AIコンポーネント - セマンティックビュー、検索サービス、エージェント、ツール';

CREATE SCHEMA IF NOT EXISTS SAM_DEMO.MARKET_DATA
    COMMENT = 'マーケットデータレイヤー - 外部ソースからの実際の市場データ';

CREATE SCHEMA IF NOT EXISTS SAM_DEMO.ML
    COMMENT = '機械学習モデル、予測、フィーチャーストア';

-- FSI_DEMO_CONFIG は他の FSI デモと共有されるため、既に存在する場合があります。
-- IF NOT EXISTS により既存のオブジェクトには一切影響を与えません。
-- 本デモでは週次リフレッシュのウォーターマーク（REFRESH_STATE）用に APP スキーマのみを使用します。
CREATE DATABASE IF NOT EXISTS FSI_DEMO_CONFIG
    COMMENT = 'FSIデモ共通設定データベース';

CREATE SCHEMA IF NOT EXISTS FSI_DEMO_CONFIG.APP
    COMMENT = 'FSIデモ共通アプリケーション状態';

-- ============================================================================
-- SECTION 4: ロールと権限
-- ============================================================================

CREATE ROLE IF NOT EXISTS FSI_DEMO_BUILD_ROLE
    COMMENT = 'FSIデモ共通のビルド・プラットフォーム用ロール';

CREATE ROLE IF NOT EXISTS SAM_DEMO_USER_ROLE
    COMMENT = 'SAMデモ利用（ランタイム）用ロール';

-- データベースレベル権限（両データベースは上で作成済みのため、アカウントレベルの CREATE DATABASE 権限は不要）
GRANT USAGE ON DATABASE SAM_DEMO TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON DATABASE SAM_DEMO TO ROLE SAM_DEMO_USER_ROLE;
GRANT CREATE SCHEMA ON DATABASE SAM_DEMO TO ROLE FSI_DEMO_BUILD_ROLE;

-- スキーマレベル権限（テーブル、ビュー、プロシージャ、関数、ステージなどすべてのオブジェクトタイプを含む）
GRANT ALL PRIVILEGES ON SCHEMA SAM_DEMO.RAW TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT ALL PRIVILEGES ON SCHEMA SAM_DEMO.CURATED TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT ALL PRIVILEGES ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT ALL PRIVILEGES ON SCHEMA SAM_DEMO.MARKET_DATA TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT ALL PRIVILEGES ON SCHEMA SAM_DEMO.ML TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON SCHEMA SAM_DEMO.CURATED TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON SCHEMA SAM_DEMO.MARKET_DATA TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON SCHEMA SAM_DEMO.ML TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA SAM_DEMO.CURATED TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA SAM_DEMO.MARKET_DATA TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA SAM_DEMO.ML TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA SAM_DEMO.CURATED TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA SAM_DEMO.MARKET_DATA TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA SAM_DEMO.ML TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA SAM_DEMO.CURATED TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA SAM_DEMO.MARKET_DATA TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL VIEWS IN SCHEMA SAM_DEMO.ML TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SAM_DEMO.CURATED TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SAM_DEMO.MARKET_DATA TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE VIEWS IN SCHEMA SAM_DEMO.ML TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON ALL STAGES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON FUTURE STAGES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
-- PDFソースステージへの READ 権限により、Snowflake CoWork が Cortex Search の引用から
-- 元ドキュメントを開けるようになります（エージェント検索ツールが stage_path / relative_path_column を設定）。
GRANT READ ON ALL STAGES IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT READ ON FUTURE STAGES IN SCHEMA SAM_DEMO.RAW TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON ALL FUNCTIONS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON FUTURE FUNCTIONS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON ALL PROCEDURES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON FUTURE PROCEDURES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;

-- ロール階層
GRANT ROLE FSI_DEMO_BUILD_ROLE TO ROLE ACCOUNTADMIN;
GRANT ROLE FSI_DEMO_BUILD_ROLE TO ROLE SYSADMIN;
GRANT ROLE SAM_DEMO_USER_ROLE TO ROLE FSI_DEMO_BUILD_ROLE;
SET current_username = CURRENT_USER();
GRANT ROLE FSI_DEMO_BUILD_ROLE TO USER IDENTIFIER($current_username);

-- ウェアハウス権限
GRANT USAGE ON WAREHOUSE SAM_DEMO_EXECUTION_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT OPERATE ON WAREHOUSE SAM_DEMO_EXECUTION_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT MODIFY ON WAREHOUSE SAM_DEMO_EXECUTION_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON WAREHOUSE SAM_DEMO_EXECUTION_WH TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON WAREHOUSE SAM_DEMO_CORTEX_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT OPERATE ON WAREHOUSE SAM_DEMO_CORTEX_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT MODIFY ON WAREHOUSE SAM_DEMO_CORTEX_WH TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON WAREHOUSE SAM_DEMO_CORTEX_WH TO ROLE SAM_DEMO_USER_ROLE;

-- マーケットプレイスデータアクセス
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE_PUBLIC_DATA_FREE TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE_PUBLIC_DATA_FREE TO ROLE SAM_DEMO_USER_ROLE;

GRANT USAGE ON DATABASE FSI_DEMO_CONFIG TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON DATABASE FSI_DEMO_CONFIG TO ROLE SAM_DEMO_USER_ROLE;
GRANT CREATE SCHEMA ON DATABASE FSI_DEMO_CONFIG TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT ALL PRIVILEGES ON SCHEMA FSI_DEMO_CONFIG.APP TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT USAGE ON SCHEMA FSI_DEMO_CONFIG.APP TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA FSI_DEMO_CONFIG.APP TO ROLE SAM_DEMO_USER_ROLE;
GRANT SELECT ON FUTURE TABLES IN SCHEMA FSI_DEMO_CONFIG.APP TO ROLE SAM_DEMO_USER_ROLE;

-- ============================================================================
-- SECTION 5: Cortex AI権限
-- ============================================================================

-- AI/Cortex コンポーネント作成権限
GRANT CREATE AGENT ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE CORTEX SEARCH SERVICE ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE SEMANTIC VIEW ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;

-- アカウントレベルの Cortex 権限（LLM関数に必要）
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT DATABASE ROLE SNOWFLAKE.CORTEX_USER TO ROLE SAM_DEMO_USER_ROLE;

-- クロスリージョン Cortex: アカウント全体の設定であるため自動変更はせず確認のみ行います。
-- エージェントや AI 関数は ANY_REGION で最も安定動作します。
-- 制限された設定では一部モデルがこのリージョンで利用できない場合があります。結果を確認してください。
EXECUTE IMMEDIATE $$
DECLARE
    current_value VARCHAR;
BEGIN
    SHOW PARAMETERS LIKE 'CORTEX_ENABLED_CROSS_REGION' IN ACCOUNT;
    SELECT "value" INTO :current_value FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
    IF (UPPER(current_value) = 'ANY_REGION') THEN
        RETURN 'OK: CORTEX_ENABLED_CROSS_REGION は ANY_REGION に設定されています';
    END IF;
    RETURN 'WARNING: CORTEX_ENABLED_CROSS_REGION は ''' || COALESCE(current_value, '') || ''' です。最適な動作のため ANY_REGION への設定を推奨します: ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = ''ANY_REGION'';';
END;
$$;

-- ============================================================================
-- SECTION 6: Task権限（スケジューリング）
-- ============================================================================
-- タスクは常に所有者ロールの権限で実行されるため、スケジュール実行・EXECUTE TASK の
-- いずれでも OWNER ロールに EXECUTE TASK 権限が必要です。ビルドロールが以下のタスクを所有します:
--   - ドキュメントパイプラインのタスクグラフ（初回ビルドおよび週次リフレッシュで実行）
--   - WEEKLY_REFRESH_TASK
--   - プロアクティブなブリーフィングおよびアラートタスク
-- すべてのタスクが WAREHOUSE を指定するため（サーバーレスではないため）、
-- EXECUTE MANAGED TASK は付与しません。

GRANT EXECUTE TASK ON ACCOUNT TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE WAREHOUSE ON ACCOUNT TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE TASK ON SCHEMA SAM_DEMO.RAW TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE TASK ON SCHEMA SAM_DEMO.CURATED TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE TASK ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE TASK ON SCHEMA SAM_DEMO.MARKET_DATA TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT CREATE TASK ON SCHEMA SAM_DEMO.ML TO ROLE FSI_DEMO_BUILD_ROLE;


-- ============================================================================
-- SECTION 7: 週次リフレッシュ自動化（Code Bundle）
-- ============================================================================
-- 週次インクリメンタルリフレッシュは専用コンピュートプール上の Code Bundle として実行され、
-- SAM_DEMO.AI.WEEKLY_REFRESH_TASK（Pythonビルドで作成）によって駆動されます。
--
-- ロール分離: FSI_DEMO_BUILD_ROLE が自動化を所有・実行・運用します。
-- SAM_DEMO_USER_ROLE はデモ利用者ロールであり、意図的に参照（MONITOR）のみを付与します
-- （デモ中に利用者がリフレッシュを実行してデータを書き換えてしまうのを防ぐため）。

-- 週1回のみジョブを実行するため MAX_NODES = 1。
-- GEN_X64_G2_4 は CPU_X64_S の次世代相当（3 vCPU / 13 GiB、優れた価格性能比）。
-- IF NOT EXISTS は既存プールを変更しないため、既存プールを移行する場合はプールを一時停止し、
-- ALTER COMPUTE POOL ... SET INSTANCE_FAMILY を実行してから再開してください。
CREATE COMPUTE POOL IF NOT EXISTS SAM_DEMO_BUNDLE_POOL
    MIN_NODES = 1
    MAX_NODES = 1
    INSTANCE_FAMILY = GEN_X64_G2_4
    AUTO_SUSPEND_SECS = 300
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'SAMデモ 週次リフレッシュ Code Bundle 専用コンピュートプール';

GRANT USAGE ON COMPUTE POOL SAM_DEMO_BUNDLE_POOL TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT MONITOR ON COMPUTE POOL SAM_DEMO_BUNDLE_POOL TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT OPERATE ON COMPUTE POOL SAM_DEMO_BUNDLE_POOL TO ROLE FSI_DEMO_BUILD_ROLE;

-- ML ノートブック用プール（factor_discovery, market_regime_detection, credit_risk_model）。
-- 予測可能な実行環境のため、任意のプールではなくこのプールにノートブックサービスを接続してください。
-- xgboost や特に SHAP は CPU よりもメモリ律速のため、メモリ最適化タイプ
-- MEM_X64_G2_8（6 vCPU / 58 GiB）を使用します（汎用 GEN_X64_G2_8 は 6 vCPU / 28 GiB）。
CREATE COMPUTE POOL IF NOT EXISTS SAM_DEMO_ML_POOL
    MIN_NODES = 1
    MAX_NODES = 1
    INSTANCE_FAMILY = MEM_X64_G2_8
    AUTO_SUSPEND_SECS = 300
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'SAMデモ MLノートブック用コンピュートプール';

GRANT USAGE ON COMPUTE POOL SAM_DEMO_ML_POOL TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT MONITOR ON COMPUTE POOL SAM_DEMO_ML_POOL TO ROLE FSI_DEMO_BUILD_ROLE;
GRANT OPERATE ON COMPUTE POOL SAM_DEMO_ML_POOL TO ROLE FSI_DEMO_BUILD_ROLE;

-- ビルドロールが Code Bundle を作成するための権限。
-- 注: SHOW GRANTS では改名前の権限名 CREATE NOTEBOOK PROJECT として表示される場合があります。
GRANT CREATE CODE BUNDLE ON SCHEMA SAM_DEMO.AI TO ROLE FSI_DEMO_BUILD_ROLE;

-- コンピュートプール上での EXECUTE CODE BUNDLE にはクエリウェアハウスに対する
-- USAGE と MONITOR の両方が必要です（MONITOR がないとスケジュール実行時に失敗します）。
GRANT MONITOR ON WAREHOUSE SAM_DEMO_EXECUTION_WH TO ROLE FSI_DEMO_BUILD_ROLE;

-- 参照のみ: デモ利用者がタスクと実行履歴を確認できるよう MONITOR のみ付与します
-- （手動実行できないよう OPERATE および Code Bundle への USAGE は意図的に付与しません）。
GRANT MONITOR ON ALL TASKS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT MONITOR ON FUTURE TASKS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;

-- ============================================================================
-- SECTION 8: エージェントアクセス権限（Snowflake CoWork）
-- ============================================================================
-- Snowflake CoWork オブジェクトは作成しません。オブジェクトがない場合、CoWork は
-- ユーザーのロールが利用可能なすべてのエージェントを表示するため、以下の権限のみで
-- 可視性を制御できます。エージェントは呼び出し元のデフォルトロールで実行されるため、
-- エージェントが呼び出す Cortex Search サービスへの USAGE 権限も必要です。
-- FUTURE 権限はビルドで新規作成されるオブジェクトに、ALL 権限は再実行時の既存オブジェクトに適用されます。
--
-- アカウントに既存の CoWork オブジェクトがある場合（SHOW SNOWFLAKE INTELLIGENCES）、
-- CoWork はそのオブジェクトに追加されたエージェントのみを表示し、ビルド時に警告が記録されます。

GRANT USAGE ON ALL AGENTS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON FUTURE AGENTS IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON ALL CORTEX SEARCH SERVICES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;
GRANT USAGE ON FUTURE CORTEX SEARCH SERVICES IN SCHEMA SAM_DEMO.AI TO ROLE SAM_DEMO_USER_ROLE;

-- ============================================================================
-- SECTION 9: デモのビルド（Code Bundle）
-- ============================================================================
-- フルビルドはファイルを開いて「Run」をクリックする代わりに Code Bundle として実行します。
-- パッケージは code_bundle.yml から宣言的にインストールされるため手動 pip は不要で、
-- すべての実行履歴が CODE_BUNDLE_HISTORY に記録されます。
--
-- ソースにはステージではなく Workspace の live パスを使用します（ブートストラップ問題の解消:
-- ステージへのアップロードには Python クライアントが必要ですが、このバンドル自体が Python を
-- 実行する手段であるため）。一方、ビルド内で後から作成される週次リフレッシュ用バンドル
-- （SAM_WEEKLY_BUNDLE）は、スケジュールタスクがユーザーの Workspace に依存しないようステージを使用します。
--
-- 前提条件: 先頭の Section 0 で $ws_name と $bundle_src が設定されていること。

USE ROLE FSI_DEMO_BUILD_ROLE;
USE DATABASE SAM_DEMO;
USE SCHEMA AI;
USE WAREHOUSE SAM_DEMO_EXECUTION_WH;

-- 作成前に Section 0 で解決されたワークスペース名とソースパスを確認
SELECT $ws_name AS workspace_name, $bundle_src AS bundle_source;

SET create_bundle_stmt =
    'CREATE OR REPLACE CODE BUNDLE SAM_DEMO.AI.SAM_BUILD_BUNDLE FROM ''' || $bundle_src ||
    ''' COMMENT = ''SAM demo full environment build''';

EXECUTE IMMEDIATE $create_bundle_stmt;

-- 重要: 上記ステートメントの結果を確認してください。ワークスペース名が誤っていても
-- ここではエラーにならず、警告のみが返ります:
--   "source directory ... does not exist or contains no files"
-- この警告が出た場合は、続行する前に $ws_name を修正して再実行してください。

-- ----------------------------------------------------------------------------
-- ビルドを実行します。所要時間は約45〜60分で同期実行されるため、ワークシートを
-- 開いたままにしてください。進捗はクエリ結果に表示されます。
--
-- 実測値: 単一の CPU_X64_S ノード上の SAM_DEMO_BUNDLE_POOL で 56 分。
-- 大半は Python 側のドキュメント生成（コンピュートプール上の CPU 律速）のため、
-- 高速化したい場合はプールの INSTANCE_FAMILY を調整してください。
-- ----------------------------------------------------------------------------
EXECUTE CODE BUNDLE SAM_DEMO.AI.SAM_BUILD_BUNDLE
    ENTRYPOINT = 'python/workspace_main.py'
    ARGUMENTS  = ('--skip-automation');

-- 上記は週次リフレッシュ自動化なしでビルドするため、デモデータはビルド日時点で固定されます。
-- 毎週月曜日に価格・ドキュメント・ブリーフィングを更新する週次リフレッシュタスクも
-- 導入する場合は、ARGUMENTS = ('--skip-automation') を削除するか、後から以下を実行してください:
--
--   EXECUTE CODE BUNDLE SAM_DEMO.AI.SAM_BUILD_BUNDLE
--       ENTRYPOINT = 'python/workspace_main.py'
--       ARGUMENTS  = ('--scope', 'automation');
--
-- フルリビルドせずに一部のみ再構築したい場合の便利なスコープ指定:
--
--   ARGUMENTS = ('--scope', 'agents')      -- 8エージェントのみ再デプロイ（約4分）
--   ARGUMENTS = ('--scope', 'semantic')    -- セマンティックビューのみ
--   ARGUMENTS = ('--scope', 'search')      -- Cortex Search サービスのみ
--   ARGUMENTS = ('--scope', 'ai')          -- semantic + search + agents
--   ARGUMENTS = ('--scope', 'data')        -- データレイヤーのみ（MLモデル含む）
--   ARGUMENTS = ('--scope', 'ml')          -- レジーム・信用PDモデルの学習／登録（PRODUCTIONエイリアス）／スコアリングおよびPD What-Ifプロシージャ
--   ARGUMENTS = ('--scope', 'automation')  -- 週次リフレッシュタスクのみ
--
-- Python ファイルを編集した後: バンドルバージョンはイミュータブルなスナップショットのため、
-- 更新するまでは作成時のコードが実行され続けます。コミット・プッシュして Workspace に
-- pull した後、上記の CREATE OR REPLACE を再実行するか、バージョンを追加してください:
--
--   ALTER CODE BUNDLE SAM_DEMO.AI.SAM_BUILD_BUNDLE ADD VERSION FROM <$bundle_src>;
--
-- 実行履歴はいつでも確認できます:
--
--   SELECT ENTRYPOINT, STATUS, START_TIME, END_TIME, ERROR_MESSAGE
--   FROM TABLE(SNOWFLAKE.INFORMATION_SCHEMA.CODE_BUNDLE_HISTORY(
--       BUNDLE_NAME => 'SAM_BUILD_BUNDLE', DATABASE => 'SAM_DEMO', SCHEMA => 'AI'));

-- ============================================================================
-- 完了 — 次のステップ
-- ============================================================================
--
-- 上記のビルドにより、データ、セマンティックビュー、検索サービス、エージェントが作成されました。
--
-- 完了後:
--   - Snowflake CoWork を開いてエージェントを操作
--   - MLワークフローのデモにはノートブック（factor_discovery, market_regime_detection,
--     credit_risk_model）を使用。ノートブックサービスは任意のプールではなく、サイズ最適化済みの
--     SAM_DEMO_ML_POOL（メモリ最適化、6 vCPU / 58 GiB）に接続し、Artifact Repository に
--     SNOWFLAKE.SNOWPARK.PYPI_SHARED_REPOSITORY を選択してください。
--
-- バンドルではなくインタラクティブに試行錯誤したい場合:
--   Workspace で python/workspace_main.py を開き、ターミナルから一度だけ
--     pip install -r "$PWD/requirements-workspace.txt"
--   を実行してカーネルを再起動し、「Run」をクリックしてください（引数なしでフルビルド相当）。
--   編集のたびにバンドルバージョンを更新する手間を省けます。
--
-- ============================================================================
-- 週次リフレッシュ — 継続運用
-- ============================================================================
-- ビルドにより SAM_DEMO.AI.WEEKLY_REFRESH_TASK が作成されます（毎週月曜 06:00 UTC に実行）。
-- 価格、取引、ポジション、推奨、定期ドキュメントが1週間分自動で進みます。
--
-- 運用コマンド（ローカルチェックアウトまたは Workspace ターミナルから実行）:
--
--   状態確認         python python/weekly_refresh_main.py --mode status
--                    自動化が異常（タスク停止、バンドル欠如、実行失敗）の場合は非ゼロ終了し理由を表示。
--
--   変更デプロイ     python python/weekly_refresh_main.py --mode deploy
--                    Python ファイル編集後に必須。デプロイするまでスケジュール実行は旧コードを使用します。
--
--   ギャップ補完     python python/weekly_refresh_main.py --mode catch-up --weeks N
--                    1週間ずつ進めることで、休止していたデモの週次履歴を段階的に再構築します。
--
--   一時停止／再開   python python/weekly_refresh_main.py --mode pause
--                    python python/weekly_refresh_main.py --mode resume
--
-- ローカルから実行する場合は上記に --connection-name <conn> を追加してください。
--
-- 注: 6つの Marketplace ストリームのうち4つは1日の staleness 期間を持つため、長期停止後の
-- リフレッシュは自動的に日付ウィンドウ読み取りにフォールバックします（正常動作です）。
--
-- ============================================================================

SELECT 'セットアップ完了 — インフラストラクチャの作成と Code Bundle によるデモビルドが完了しました。' AS status;
