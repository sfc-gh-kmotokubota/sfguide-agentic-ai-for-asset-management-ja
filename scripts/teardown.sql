-- ============================================================================
-- Agentic AI for Asset Management - クリーンアップスクリプト（Teardown）
-- ============================================================================
-- scripts/setup.sql およびビルドで作成されたすべてのオブジェクトを削除します。
-- ACCOUNTADMIN ロールでスクリプト全体を実行してください。すべてのステートメントに
-- IF EXISTS が付いているため、再実行や途中状態のクリーンアップにも安全です。
--
-- 意図的に残されるもの:
--   - Step 1 で作成した Git Workspace。Projects > Workspaces から手動削除してください。
--
-- FSI_DEMO_BUILD_ROLE と FSI_DEMO_CONFIG データベースは他の FSI デモと共有されます。
-- 同じアカウントで別の FSI デモを使用している場合は、実行前にこれらを削除する行を
-- 取り除いてください。
-- ============================================================================

USE ROLE ACCOUNTADMIN;

-- ----------------------------------------------------------------------------
-- 1. オブジェクト削除中に起動しないよう週次リフレッシュタスクを停止
-- ----------------------------------------------------------------------------
ALTER TASK IF EXISTS SAM_DEMO.AI.WEEKLY_REFRESH_TASK SUSPEND;

-- ----------------------------------------------------------------------------
-- 2. データベースの削除
-- ----------------------------------------------------------------------------
-- SAM_DEMO にはすべてのデータ、セマンティックビュー、検索サービス、エージェント、
-- ツール、MLモデル、ステージ、タスク、および両方の Code Bundle が含まれます。
DROP DATABASE IF EXISTS SAM_DEMO;
DROP DATABASE IF EXISTS FSI_DEMO_CONFIG;

-- setup.sql で Snowflake Public Data (Free) リスティングからマウントされたDB。
-- 他に誰も使用していないことが確実な場合のみコメント解除して削除してください。
-- DROP DATABASE IF EXISTS SNOWFLAKE_PUBLIC_DATA_FREE;

-- ----------------------------------------------------------------------------
-- 3. コンピュートプールの削除
-- ----------------------------------------------------------------------------
-- STOP ALL によりプールを使用中のノートブックサービスやバンドル実行を停止します
-- （停止しないと DROP COMPUTE POOL が拒否されます）。
ALTER COMPUTE POOL IF EXISTS SAM_DEMO_BUNDLE_POOL STOP ALL;
DROP COMPUTE POOL IF EXISTS SAM_DEMO_BUNDLE_POOL;
ALTER COMPUTE POOL IF EXISTS SAM_DEMO_ML_POOL STOP ALL;
DROP COMPUTE POOL IF EXISTS SAM_DEMO_ML_POOL;

-- ----------------------------------------------------------------------------
-- 4. ウェアハウスの削除
-- ----------------------------------------------------------------------------
DROP WAREHOUSE IF EXISTS SAM_DEMO_EXECUTION_WH;
DROP WAREHOUSE IF EXISTS SAM_DEMO_CORTEX_WH;

-- ----------------------------------------------------------------------------
-- 5. ロールの削除
-- ----------------------------------------------------------------------------
DROP ROLE IF EXISTS SAM_DEMO_USER_ROLE;
DROP ROLE IF EXISTS FSI_DEMO_BUILD_ROLE;
