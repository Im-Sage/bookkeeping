# 轻账本（Bookkeeping）项目交付报告

> 报告日期：2026-12-23  
> 项目路径：`e:\demo\bookkeeping`  
> 当前分支：`feat/realtime-wealth-monitor`（基于 `main` 提交 `44274f8` 派生，按第六步计划随本轮提交合并至 `main` 并推送远程 `origin`）  
> 文档状态：最终版（覆盖 Phase 1–4、5 项上线前审计修补与全套极简金融风 UI 精修）  
> 对齐基准：[REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md)、[STAGE0_ALIGNMENT_REPORT.md](file:///e:/demo/bookkeeping/STAGE0_ALIGNMENT_REPORT.md)

---

## 1. 项目概述

本项目已从原规划的 **Android 单机 SQLite 记账 App**（见根目录三份规划 PDF），完成至 **手机端 + 电脑端（Web / 桌面）实时同步的个人总资产与现金流监控工具「轻账本」** 的全部代码重构与单元测试建设。

### 核心升级点
- **数据层升级**：彻底移除本地 `sqflite` 与移动端专属 `flutter_file_dialog`，全端统一基于 `supabase_flutter`（PostgreSQL + PostgREST + RPC + Realtime）与 `file_selector`。
- **资产模型升级**：从单纯「收入/支出」升级为覆盖 **活期现金流、定期存款/大额存单、银行理财（活期/净值型）、短期负债（信用卡待还等）** 的完整个人资产负债表与现金流监控模型。
- **工程原则保留**：全程使用 **整数「分」（`int` / `BIGINT`）存储金额**、**基点（`bps`）存储年化利率**、**软删除（`is_deleted`）**、**`TIMESTAMPTZ` / `DATE` 规范**、**`provider` 状态管理** 与 **清晰分层架构**。

---

## 2. Git 分支与交付状态

| 项 | 状态 |
| --- | --- |
| 基线分支 `main` | 派生起点为 `44274f8 feat: complete local bookkeeping app`（随第六步以 `--ff-only` 合并 `feat/realtime-wealth-monitor` 并推送 `origin`） |
| 开发分支 `feat/realtime-wealth-monitor` | Phase 1–4 已提交（至 `b21cdaf`），本轮提交合并 5 项上线前审计修补、全套 UI 精修与本交付报告 |
| 代码统计 | `lib/` 下 **47** 个 Dart 源码文件、`test/` 下 **17** 个测试文件、[schema.sql](file:///e:/demo/bookkeeping/supabase/schema.sql)（49,645 字节）、[daily_snapshot.yml](file:///e:/demo/bookkeeping/.github/workflows/daily_snapshot.yml)（1,570 字节） |

### 阶段提交记录

| Commit | 阶段 | 核心内容 |
| --- | --- | --- |
| `53870c6` | Phase 1 | `supabase/schema.sql`、`.gitignore` / `.env.example`、Android/macOS 权限补齐、全端应用名统一「轻账本」、`supabase_flutter` / `fl_chart` 接入、鉴权门禁、`money_utils.dart`、`app_theme.dart`、响应式壳层 |
| `4786e9d` | Phase 2 | `Category` / `Transaction` 云端迁移、`Account` 模块、内部转账与原子 RPC、自定义日期筛选、旧版 JSON 增量迁移向导、`RealtimeSyncService` |
| `9f200aa` | Phase 3 | `soft_delete_wealth_holding` RPC、定存/大额存单卡片与计息进度条、理财一键批量校准页、到期日历与 7/30 天临期预警、赎回弹窗 |
| `b21cdaf` | Phase 4 | 实时资产驾驶舱 `fl_chart` 折线图与类别/银行分布饼图、`statistics` 云端迁移与饼/柱/折线图、全量 JSON & UTF-8 BOM CSV 导出、每日快照 GitHub Actions 工作流 |
| 本轮收尾提交 | Phase 5 / 精修 | 5 项上线前审计修补（`matured` 持仓汇总/赎回/校准、赎回目标账户校验、禁止直改定存/理财关联流水、11 个用户 RPC 权限收紧、`daily_snapshot.yml` `sb_secret_` 鉴权头兼容）、全套极简金融风 UI 精修（`FinanceColors`、等宽数字、分类图标选择器、隐私隐藏金额、按日分组流水卡片、宽屏弹窗记账等）与最终交付报告 |

---

## 3. 系统架构与目录清单

```mermaid
flowchart TB
  subgraph Client["Flutter 六端客户端（Android / iOS / Web / Windows / macOS / Linux）"]
    UI["ResponsiveShell (窄屏 BottomBar+FAB / 宽屏 NavigationRail)"]
    Tabs["总览 Dashboard / 明细 Transactions / 理财 Wealth / 统计 Statistics / 设置 Settings"]
    Prov["Provider 状态层\nCategory / Account / Transaction / Wealth / Dashboard / Statistics"]
    Repo["Repository 层（纯 Dart，无 dart:io / sqflite）"]
    RT["RealtimeSyncService (250ms 防抖)"]
    FileIO["FileIoService (file_selector)"]
  end

  subgraph Cloud["Supabase 后端"]
    Auth["Supabase Auth (单用户邮箱登录)"]
    PG["PostgreSQL + RLS (auth.uid() = user_id)"]
    RPC["原子账务 RPC 事务函数"]
    Pub["Realtime Publication (5 张表)"]
  end

  GH["GitHub Actions (每日 00:05 北京时间)\nservice_role 调用快照 RPC"]

  UI --> Tabs --> Prov --> Repo
  Tabs --> FileIO
  Repo --> Auth
  Repo --> PG
  Repo --> RPC
  Pub --> RT --> Prov
  GH --> RPC
```

### 关键交付文件清单

| 分层 | 文件 | 说明 |
| --- | --- | --- |
| 云端数据库 | [schema.sql](file:///e:/demo/bookkeeping/supabase/schema.sql) | 幂等 SQL：5 张表、触发器、索引、RLS、Realtime、全部原子 RPC |
| 定时任务 | [daily_snapshot.yml](file:///e:/demo/bookkeeping/.github/workflows/daily_snapshot.yml) | 每日快照写入与 Supabase 免费版防休眠 |
| 环境模板 | [.env.example](file:///e:/demo/bookkeeping/.env.example) / [.gitignore](file:///e:/demo/bookkeeping/.gitignore) | 严格隔离 `.env` 与 `.env.*`，保留模板 |
| Core | [supabase_config.dart](file:///e:/demo/bookkeeping/lib/core/supabase/supabase_config.dart) | `--dart-define-from-file` 读取、`publishableKey` 适配、`sb_secret_` 拦截 |
| Core | [realtime_sync_service.dart](file:///e:/demo/bookkeeping/lib/core/supabase/realtime_sync_service.dart) | 按 `user_id` 订阅 5 张表，250ms 防抖聚合刷新 |
| Core | [money_utils.dart](file:///e:/demo/bookkeeping/lib/core/utils/money_utils.dart) | 整数分/元互转、bps 互转、定存按天简单计息、日期格式化 |
| Core | [accounting_utils.dart](file:///e:/demo/bookkeeping/lib/core/utils/accounting_utils.dart) | 纯 Dart 账务规则（统一负债符号、回滚、估值盈亏、防重算汇总） |
| Core | [uuid_v5.dart](file:///e:/demo/bookkeeping/lib/core/utils/uuid_v5.dart) | RFC 4122 UUID v5（旧备份幂等迁移） |
| Core | [file_io_service.dart](file:///e:/demo/bookkeeping/lib/core/utils/file_io_service.dart) | 全平台 `file_selector` 统一读写封装 |
| 鉴权 | [auth_gate.dart](file:///e:/demo/bookkeeping/lib/features/auth/widgets/auth_gate.dart)、[login_page.dart](file:///e:/demo/bookkeeping/lib/features/auth/pages/login_page.dart) | 配置未就绪引导页 + 单用户邮箱密码登录门禁 |
| 账户 | [account_model.dart](file:///e:/demo/bookkeeping/lib/features/account/models/account_model.dart)、[account_repository.dart](file:///e:/demo/bookkeeping/lib/features/account/repositories/account_repository.dart)、[account_provider.dart](file:///e:/demo/bookkeeping/lib/features/account/providers/account_provider.dart)、[account_manage_page.dart](file:///e:/demo/bookkeeping/lib/features/account/pages/account_manage_page.dart) | 4 类账户分组管理、负债正数语义、定存/理财账户余额锁定 |
| 分类 | [category_model.dart](file:///e:/demo/bookkeeping/lib/features/category/models/category_model.dart)、[category_repository.dart](file:///e:/demo/bookkeeping/lib/features/category/repositories/category_repository.dart)、[category_provider.dart](file:///e:/demo/bookkeeping/lib/features/category/providers/category_provider.dart)、[category_manage_page.dart](file:///e:/demo/bookkeeping/lib/features/category/pages/category_manage_page.dart) | 活跃重名拦截（兼容 `23505`）、软删除、上/下移排序 |
| 流水 | [transaction_model.dart](file:///e:/demo/bookkeeping/lib/features/transaction/models/transaction_model.dart)、[transaction_filter.dart](file:///e:/demo/bookkeeping/lib/features/transaction/models/transaction_filter.dart)、[transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart)、[transaction_provider.dart](file:///e:/demo/bookkeeping/lib/features/transaction/providers/transaction_provider.dart)、[add_transaction_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/add_transaction_page.dart)、[transaction_list_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/transaction_list_page.dart)、[transaction_formatters.dart](file:///e:/demo/bookkeeping/lib/features/transaction/transaction_formatters.dart) | 4 类流水（支出/收入/转账/估值校准）、RPC 原子读写、自定义日期与多维筛选、防误触 `PopupMenuButton` |
| 理财 | [wealth_holding_model.dart](file:///e:/demo/bookkeeping/lib/features/wealth/models/wealth_holding_model.dart)、[wealth_repository.dart](file:///e:/demo/bookkeeping/lib/features/wealth/repositories/wealth_repository.dart)、[wealth_provider.dart](file:///e:/demo/bookkeeping/lib/features/wealth/providers/wealth_provider.dart)、[wealth_page.dart](file:///e:/demo/bookkeeping/lib/features/wealth/pages/wealth_page.dart)、[wealth_holding_form_page.dart](file:///e:/demo/bookkeeping/lib/features/wealth/pages/wealth_holding_form_page.dart)、[wealth_calibration_page.dart](file:///e:/demo/bookkeeping/lib/features/wealth/pages/wealth_calibration_page.dart) | 定存计息进度条、一键批量校准页、到期月历与 7/30 天临期预警、赎回弹窗 |
| 驾驶舱 | [asset_snapshot_model.dart](file:///e:/demo/bookkeeping/lib/features/dashboard/models/asset_snapshot_model.dart)、[dashboard_repository.dart](file:///e:/demo/bookkeeping/lib/features/dashboard/repositories/dashboard_repository.dart)、[dashboard_provider.dart](file:///e:/demo/bookkeeping/lib/features/dashboard/providers/dashboard_provider.dart)、[dashboard_page.dart](file:///e:/demo/bookkeeping/lib/features/dashboard/pages/dashboard_page.dart)、[app_shell_page.dart](file:///e:/demo/bookkeeping/lib/features/dashboard/pages/app_shell_page.dart) | 4 大指标卡、临期横幅、`fl_chart` 历史净值折线图、类别/银行分布饼图 |
| 统计 | [statistics_models.dart](file:///e:/demo/bookkeeping/lib/features/statistics/models/statistics_models.dart)、[statistics_repository.dart](file:///e:/demo/bookkeeping/lib/features/statistics/repositories/statistics_repository.dart)、[statistics_provider.dart](file:///e:/demo/bookkeeping/lib/features/statistics/providers/statistics_provider.dart)、[statistics_page.dart](file:///e:/demo/bookkeeping/lib/features/statistics/pages/statistics_page.dart) | 本月汇总、分类支出饼图与排行、近 7 天补零柱状图、近 12 个月折线图 |
| 设置与备份 | [backup_repository.dart](file:///e:/demo/bookkeeping/lib/features/settings/repositories/backup_repository.dart)、[settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart) | 账号/登出、主题切换、旧版 JSON 增量迁移向导、全量 JSON 与 UTF-8 BOM CSV 导出 |
| 主题与公共组件 | [app_theme.dart](file:///e:/demo/bookkeeping/lib/shared/themes/app_theme.dart)、[responsive_shell.dart](file:///e:/demo/bookkeeping/lib/shared/widgets/responsive_shell.dart)、[metric_card.dart](file:///e:/demo/bookkeeping/lib/shared/widgets/metric_card.dart)、[empty_state.dart](file:///e:/demo/bookkeeping/lib/shared/widgets/empty_state.dart)、[page_container.dart](file:///e:/demo/bookkeeping/lib/shared/widgets/page_container.dart)、[category_icons.dart](file:///e:/demo/bookkeeping/lib/shared/utils/category_icons.dart) | Light / Dark 双套 Material 3 主题、`FinanceColors` 扩展、等宽数字、`LayoutBuilder` 响应式导航壳层、宽屏居中容器与分类图标映射 |
| 入口 | [main.dart](file:///e:/demo/bookkeeping/lib/main.dart) | 注册全部 6 个 Provider，应用标题「轻账本」 |

---

## 4. 依赖变更总览（[pubspec.yaml](file:///e:/demo/bookkeeping/pubspec.yaml)）

| 变更类型 | 包名 | 版本 | 说明 |
| --- | --- | --- | --- |
| 保留 | `provider` | `^6.1.5+1` | 状态管理（未切换至 Riverpod/Bloc） |
| 保留 | `intl` | `^0.20.3` | 金额千分位与日期时间格式化 |
| 保留 | `file_selector` | `^1.1.0` | 全 6 平台统一文件导入导出 |
| 保留 | `cupertino_icons` | `^1.0.8` | 基础图标 |
| 新增 | `supabase_flutter` | `^2.13.0`（锁定 `2.18.5`） | 稳定版 `2.x`，支持 `publishableKey` |
| 新增 | `fl_chart` | `^1.3.2` | 折线图 / 饼图 / 柱状图 |
| 新增（显式） | `crypto` | `^3.0.8` | SHA-1 计算确定性 UUID v5 |
| **移除** | `sqflite` | — | 原仅支持 Android/iOS/macOS，已彻底清除 |
| **移除** | `flutter_file_dialog` | — | 原仅支持 Android/iOS，已收敛为 `file_selector` |
| **移除** | `path` | — | 仅 `AppDatabase` 直接依赖，已清理 |

---

## 5. 数据库与核心业务规则对齐

### 5.1 数据表与安全策略
- **5 张表**：`categories`、`accounts`、`transactions`、`wealth_holdings`、`asset_snapshots`
- **RLS 全覆盖**：5 张表均启用 Row Level Security，`SELECT / INSERT / UPDATE / DELETE` 均授权给 `authenticated` 且限定 `auth.uid() = user_id`
- **Realtime 全开启**：5 张表均通过幂等 `DO $$` 块加入 `supabase_realtime` publication
- **关键约束**：`transactions` 具有 `chk_transactions_shape` 四类型结构校验与 `amount_cents > 0`；`categories` 具有活跃同名同类型唯一索引；`wealth_holdings` 校验本金/市值非负与起息/到期日顺序

### 5.2 原子 RPC 与账务一致性
| RPC 函数 | 作用与关键约束 |
| --- | --- |
| `seed_default_categories()` | 首次登录且无任何分类记录时，幂等写入 9 支出 + 5 收入默认分类 |
| `create_transaction(...)` / `create_transfer(...)` | 单事务写入 `expense` / `income` / `transfer` 并同步更新账户余额（按 UUID 顺序加锁防死锁）；经 `_assert_non_wealth_account` 阻止直连定存/理财账户 |
| `update_transaction(...)` | 先逆转原流水对账户余额的影响，再应用新流水影响；编辑时兼容保留已软删的历史分类；禁止直接修改 `valuation_adjust` 及涉及定存/理财账户的流水 |
| `soft_delete_transaction(...)` | 先逆转账户余额影响，再标记 `is_deleted = true`；禁止直接删除 `valuation_adjust` 及涉及定存/理财账户的流水 |
| `upsert_wealth_holding(...)` | 新增/编辑存款或理财，可选扣款活期账户生成买入 `transfer`，并同步 `accounts.balance_cents` |
| `redeem_wealth_holding(...)` | 兼容 `active` / `matured` 持仓；校验 `p_target_account_id` 为未删除的 `cash_checking` / `liability` 账户；记录赎回盈亏 `valuation_adjust`（若差额非 0）、生成回款 `transfer`、置为 `redeemed` 并同步账户余额 |
| `calibrate_wealth_holdings(...)` | 批量校准 `active` / `matured` 持仓市值与 `last_calibrated_at`；**差额为 0 时不插入 `valuation_adjust`**；统一调用 `_sync_wealth_account_balance` 同步所属账户余额 |
| `soft_delete_wealth_holding(...)` | 软删除持仓并自动重算所属账户 `balance_cents` |
| `import_legacy_backup(...)` | 增量合并旧版 JSON：活跃同名同类型分类复用既有 ID；交易按 `ON CONFLICT (id) DO NOTHING` 幂等写入；默认**不改写**活期账户余额，仅在 `p_recalculate_balance = true` 时按本次新增有效流水累加差额 |
| `record_daily_asset_snapshot(...)` | 登录用户手动/按需记录当日快照（默认 `Asia/Shanghai` 日期） |
| `record_all_users_daily_asset_snapshots(...)` | **仅授权 `service_role`**，供 GitHub Actions 每日定时快照与防休眠调用（支持 `sb_secret_` 仅传 `apikey` 头） |
| 权限收紧 | 全部 11 个用户 RPC 与辅助函数 `_assert_non_wealth_account` 均已补齐 `REVOKE ALL ON FUNCTION ... FROM PUBLIC, anon` |

### 5.3 核心口径校验
- **负债符号规则**：`liability` 存正整数「待还负债金额」；`from_account` 使其增加、`to_account` 使其减少（还信用卡 `checking -> liability` 同步降低现金与负债，净资产不变）。
- **资产防重算口径**：`total_assets_cents` 严格仅累加非负债 `accounts.balance_cents`；`fixed_deposit` 与 `wealth_product` 账户余额由名下 `active` 与 `matured`（已到期未赎回）持仓市值经 RPC 同步维护，绝不叠加 `wealth_holdings`。
- **定存预估计息**：`(principalCents * annualRateBps * elapsedDays / 10000 / 365).round()`，UTC 日历日计算，到期后封顶；看板与理财页共享「总资产含定存预估应计利息」开关。
- **旧版 JSON 迁移幂等种子**：分类 `user_id + ':category:' + legacy_id`；交易 `user_id + ':tx:' + legacy_id + ':' + created_at`（**不含 `exported_at`**）。
- **统计与筛选口径**：`income` / `expense` 才计入日常收支；`transfer` 与 `valuation_adjust` 严禁污染收支排行、7 日柱状图与 12 月趋势图；所有查询区间按本地时区边界转 UTC 查询并按本地时间分桶。

---

## 6. 质量校验与测试结果

| 校验项 | 结果 |
| --- | --- |
| `dart analyze` | **`No issues found!`**（0 error / 0 warning / 0 info） |
| `flutter test --no-pub --reporter expanded` | **`46/46 All tests passed!`**（覆盖 17 个测试文件） |
| 敏感信息与旧插件检查 | `lib/` 内无 `sqflite`、`flutter_file_dialog`、`dart:io`、`withOpacity` 引用，无硬编码 URL / 密钥（仅有 `sb_secret_` 客户端安全拦截） |
| 环境版本 | Flutter `3.44.6`（`channel stable`）/ Dart `3.12.2` |

### 17 个测试文件覆盖范围
- 核心工具：[money_utils_test.dart](file:///e:/demo/bookkeeping/test/money_utils_test.dart)、[accounting_utils_test.dart](file:///e:/demo/bookkeeping/test/accounting_utils_test.dart)、[uuid_v5_test.dart](file:///e:/demo/bookkeeping/test/uuid_v5_test.dart)、[supabase_config_test.dart](file:///e:/demo/bookkeeping/test/supabase_config_test.dart)、[transaction_formatters_test.dart](file:///e:/demo/bookkeeping/test/transaction_formatters_test.dart)
- 状态与业务：[account_provider_test.dart](file:///e:/demo/bookkeeping/test/account_provider_test.dart)、[category_provider_test.dart](file:///e:/demo/bookkeeping/test/category_provider_test.dart)、[transaction_provider_test.dart](file:///e:/demo/bookkeeping/test/transaction_provider_test.dart)、[transaction_filter_test.dart](file:///e:/demo/bookkeeping/test/transaction_filter_test.dart)、[wealth_provider_test.dart](file:///e:/demo/bookkeeping/test/wealth_provider_test.dart)、[dashboard_distribution_test.dart](file:///e:/demo/bookkeeping/test/dashboard_distribution_test.dart)、[statistics_provider_test.dart](file:///e:/demo/bookkeeping/test/statistics_provider_test.dart)、[statistics_repository_test.dart](file:///e:/demo/bookkeeping/test/statistics_repository_test.dart)
- 备份迁移与导出：[backup_repository_test.dart](file:///e:/demo/bookkeeping/test/backup_repository_test.dart)、[backup_export_test.dart](file:///e:/demo/bookkeeping/test/backup_export_test.dart)
- 响应式与 UI 精修：[responsive_shell_test.dart](file:///e:/demo/bookkeeping/test/responsive_shell_test.dart)、[ui_polish_test.dart](file:///e:/demo/bookkeeping/test/ui_polish_test.dart)

---

## 7. 尚未实测项、已知边界与后续建议

以下项目在当前纯本地静态与单元测试环境中**尚未连接真实外部环境/真机验证**，建议您在上线前逐项走查：

1. **真实 Supabase 联调**：尚未在您的真实 Supabase 项目中执行 [schema.sql](file:///e:/demo/bookkeeping/supabase/schema.sql)，也未端到端实测邮箱登录、RLS 越权拦截、全部原子 RPC 及手机端 + Chrome Web 端双向 Realtime 推送延迟。
2. **移动端 `file_selector` 保存实测**：已移除 `flutter_file_dialog`，全端统一调用 `getSaveLocation` + `XFile.fromData(...).saveTo(...)`；需在 Android / iOS 真机或模拟器实测导出 JSON 与 CSV 文件保存流程（`file_selector_android 0.5.2+8` / `file_selector_ios 0.5.3+5` 若在特定系统版本有兼容性问题，再按平台做隔离降级）。
3. **跨端构建与运行验证**：尚未执行 `flutter build web` / `flutter build apk` / `flutter build windows` 真机与桌面端打包验证（Windows 窗口标题已使用纯 ASCII 转义 `L"\u8F7B\u8D26\u672C"` 预防 MSVC `/W4 /WX` 编码警告）。
4. **GitHub Actions 实跑**：[daily_snapshot.yml](file:///e:/demo/bookkeeping/.github/workflows/daily_snapshot.yml) 尚未推送至 GitHub、尚未配置 Secrets，需推送后手动点击 `Run workflow` 验证返回 HTTP 200。
5. **发布包装与可选增强（非阻塞）**：
   - Android `applicationId` 仍为占位 `com.example.bookkeeping`，Release 构建仍使用 debug 签名；
   - 应用图标仍为默认 Flutter 图标（后续可引入 `flutter_launcher_icons`）；
   - 当前支持「旧版单机 JSON → 云端增量迁移」与「新版全量 5 表 JSON / CSV 导出」，尚未提供「新版 5 表全量 JSON 云端恢复导入」；
   - 分类管理目前使用上/下移按钮排序（可按需升级为拖拽排序）；暂未提供「最近删除回收站」。

---

## 8. 上线与快速启动清单

1. **初始化 Supabase**：
   - 登录 Supabase Dashboard → **SQL Editor** → 粘贴并执行 [schema.sql](file:///e:/demo/bookkeeping/supabase/schema.sql)；
   - 前往 **Authentication → Users** 创建您的单用户邮箱账号（建议确认邮箱并关闭公开注册）。
2. **本地注入环境变量并启动**：
   ```powershell
   Copy-Item .env.example .env
   # 编辑 .env 填入 SUPABASE_URL 与 SUPABASE_PUBLISHABLE_KEY（严禁填入 sb_secret_ / service_role）
   flutter run --dart-define-from-file=.env -d chrome
   flutter run --dart-define-from-file=.env
   ```
3. **导入历史数据（可选）**：
   - 登录新版 App →「设置」→「导入旧版 JSON 备份」→ 选择旧版 `bookkeeping_backup_*.json` → 选择/新建默认活期账户 → 确认增量合并（默认不改写活期余额）。
4. **启用每日快照与防休眠（第六步收尾）**：
   - 代码已按第六步计划提交至 `feat/realtime-wealth-monitor`、以 `--ff-only` 合并回 `main` 并推送至 `origin`；
   - 接下来需在 GitHub 网页端 **Settings → Secrets and variables → Actions** 新增 `SUPABASE_URL` 与 `SUPABASE_SERVICE_ROLE_KEY`（使用 `sb_secret_...` 或旧版 `service_role` 密钥，严禁填入 `sb_publishable_`）；
   - 前往 **Actions** 页手动触发 `Daily Asset Snapshot & Supabase Keep-Alive` 验证运行成功（默认每日北京时间 `00:05` / UTC `16:05` 自动运行）。
5. **仓库可见性检查**：
   - 在 GitHub 仓库 **Settings** 确认仓库为 **Private**。
