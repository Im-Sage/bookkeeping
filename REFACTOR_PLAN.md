# Bookkeeping 重构任务书：多端实时个人总资产与现金流监控

## 0. 背景与约束变更声明
本项目原规划为 Android 单机 SQLite 记账 App（见根目录三份规划 PDF）。
现需求正式升级为：保留原有记账、分类、筛选、统计和备份理念，重构为「手机端 + 电脑端（Web/桌面）实时同步的个人总资产与现金流监控工具」。
资产结构以：活期现金流、银行定期存款/大额存单、银行理财（活期/净值型）、短期负债（信用卡待还等）为主。

重要说明：本任务书优先级高于根目录三份旧 PDF 中「禁止登录/禁止云同步/禁止后端」的历史约束；但旧文档中的工程原则（整数「分」存储金额、软删除、清晰分层、每阶段可编译并通过 flutter analyze）必须严格保留。

## 1. 阶段 0：强制现状对齐（未获确认前禁止修改任何代码）
1. 完整读取 pubspec.yaml、lib/ 下所有现有 Dart 源码、test/ 及平台配置文件（特别是 android/app/src/main/AndroidManifest.xml）。
2. 输出《现状评估与重构对齐报告》，逐项说明：
   - 三份规划 PDF 中的哪些功能已在 lib/ 实现，哪些尚未实现；
   - 现有 Category / Transaction 模型、Provider、Repository 的实际接口与字段；
   - flutter_file_dialog 在哪些地方被调用（需收敛为全平台可用的 file_selector）；
   - sqflite 当前承担哪些读写（说明切换为云端 Repository 后如何兼容 Web / Windows / Linux 端）；
   - 现有本地数据导出为旧版 JSON 备份后，导入 Supabase 的字段与 ID 映射方案。
3. 暂停并等待我确认报告后，切出新分支 feat/realtime-wealth-monitor，再按以下阶段推进。

## 2. 技术栈与架构硬约束
- 状态管理：继续沿用现有 provider（^6.1.5+1），不要切换为 Riverpod 或 Bloc。
- 核心新增依赖（先检查 pubspec.yaml 现有版本后增补）：
  - supabase_flutter（使用当前稳定版 ^2.x，不要使用 3.0 dev 预览版）
  - fl_chart（折线图、饼图、柱状图）
- 跨端文件读写：统一使用已有的 file_selector（覆盖 Android/iOS/Web/Windows/macOS/Linux），移除或隔离仅支持移动端的 flutter_file_dialog 调用。
- 安全与密钥管理：
  - 在 .gitignore 中补充 .env 与 .env.*（保留 .env.example）。
  - 严禁在代码中硬编码 Supabase URL 或密钥，统一通过 --dart-define-from-file 或 --dart-define 注入 SUPABASE_URL 与 SUPABASE_PUBLISHABLE_KEY。
  - Supabase.initialize() 优先适配 publishableKey（严禁将 sb_secret_ 或 service_role 密钥写入客户端）。
  - 启用单用户邮箱登录鉴权；所有数据表开启 RLS（Row Level Security），策略均绑定 auth.uid() = user_id 且授权对象为 authenticated 角色。
- 金额与时间规范：
  - 所有金额字段一律使用整数「分」：Dart 侧为 int（如 amountCents），PostgreSQL 侧为 BIGINT（如 amount_cents），严禁用 double / FLOAT / DOUBLE PRECISION 长期存储或累加金额。
  - 在 lib/core/utils/money_utils.dart 集中封装：输入字符串解析为整数分（拒绝 <= 0 或非法小数位）、整数分格式化为 ¥1,234.50、年化百分比与基点（bps）互转。
  - 事件时间戳使用 TIMESTAMPTZ（Dart 侧用 ISO 8601），纯业务日期（起息日、到期日、快照日期）使用 DATE，展示统一复用 intl。
- 目录结构扩展（在现有结构上增量添加）：
  - lib/main.dart
  - lib/core/supabase/supabase_config.dart（初始化与环境变量读取）
  - lib/core/utils/money_utils.dart（整数分与基点工具）
  - lib/features/auth/（单用户登录门禁）
  - lib/features/account/（活期/定存/理财/负债账户管理）
  - lib/features/wealth/（定存自动计息、理财批量校准、到期预警）
  - lib/features/dashboard/（响应式总资产驾驶舱与历史净值趋势）
  - lib/features/category/（延续原有分类管理：软删除 + 排序）
  - lib/features/transaction/（延续原有收支/筛选/编辑，新增内部转账与理财校准类型）
  - lib/features/statistics/（延续原有分类排行、近 7 天 / 近 12 个月收支趋势）
  - lib/features/settings/（跨端备份导出/导入、旧版 JSON 迁移器、账号登出）
  - lib/shared/widgets/（响应式导航壳层、指标卡、空状态组件）
  - lib/shared/themes/app_theme.dart（Light/Dark 主题）

## 3. Supabase 数据库设计（输出 supabase/schema.sql）
除快照表外，所有业务表均包含：id UUID PRIMARY KEY DEFAULT gen_random_uuid()、user_id UUID NOT NULL REFERENCES auth.users(id)、created_at TIMESTAMPTZ DEFAULT now()、updated_at TIMESTAMPTZ DEFAULT now()、is_deleted BOOLEAN NOT NULL DEFAULT false。

1. categories（分类表）
   - 字段：name TEXT NOT NULL、type TEXT NOT NULL CHECK (type IN ('income', 'expense'))、icon TEXT、sort_order INT NOT NULL DEFAULT 0
   - 索引：(user_id, type, is_deleted, sort_order)
   - 初始化：首次登录若为空，自动写入原规划默认分类（支出：餐饮/交通/购物/娱乐/学习/日用品/医疗/住房/其他；收入：工资/兼职/奖金/报销/其他）。

2. accounts（账户总表）
   - 字段：name TEXT NOT NULL、bank_name TEXT、type TEXT NOT NULL CHECK (type IN ('cash_checking', 'fixed_deposit', 'wealth_product', 'liability'))、balance_cents BIGINT NOT NULL DEFAULT 0、is_liquid BOOLEAN NOT NULL DEFAULT true、currency TEXT NOT NULL DEFAULT 'CNY'、sort_order INT NOT NULL DEFAULT 0
   - 说明：liability 余额用正整数分表示「待还负债金额」，计算净资产时减去。

3. transactions（现金流与账务变动流水）
   - 字段：type TEXT NOT NULL CHECK (type IN ('expense', 'income', 'transfer', 'valuation_adjust'))、category_id UUID REFERENCES categories(id)、from_account_id UUID REFERENCES accounts(id)、to_account_id UUID REFERENCES accounts(id)、amount_cents BIGINT NOT NULL CHECK (amount_cents > 0)、direction TEXT CHECK (direction IN ('gain', 'loss'))（仅 valuation_adjust 用于区分盈亏）、note TEXT、occurred_at TIMESTAMPTZ NOT NULL
   - 会计核心规则：
     - expense：扣减 from_account 余额，计入日常支出统计；
     - income：增加 to_account 余额，计入日常收入统计；
     - transfer（如活期转定存、买银行理财、还信用卡）：等额变更转出/转入账户余额，不计入日常收支统计，也不改变总资产（还信用卡同时减少活期与负债，净资产不变）；
     - 涉及账户余额变化的写入必须封装为 PostgreSQL RPC 事务函数，避免并发或中途失败导致余额与流水不一致。

4. wealth_holdings（银行存款与理财明细表）
   - 字段：account_id UUID NOT NULL REFERENCES accounts(id)、product_name TEXT NOT NULL、product_type TEXT NOT NULL CHECK (product_type IN ('fixed_deposit', 'cd', 'nav_wealth', 'liquid_wealth'))、principal_cents BIGINT NOT NULL、current_value_cents BIGINT NOT NULL、annual_rate_bps INT（年化利率基点，如 2.15% 存为 215）、start_date DATE、maturity_date DATE、status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'matured', 'redeemed'))、last_calibrated_at TIMESTAMPTZ

5. asset_snapshots（每日资产快照表）
   - 字段：snapshot_date DATE NOT NULL、total_assets_cents BIGINT NOT NULL、total_liabilities_cents BIGINT NOT NULL、net_worth_cents BIGINT NOT NULL、liquid_assets_cents BIGINT NOT NULL、wealth_assets_cents BIGINT NOT NULL
   - 唯一约束：UNIQUE (user_id, snapshot_date)

6. Realtime 与安全策略
   - 对 5 张表全部启用 RLS，并为 authenticated 角色配置基于 auth.uid() = user_id 的 SELECT / INSERT / UPDATE / DELETE 策略。
   - 执行 ALTER PUBLICATION supabase_realtime ADD TABLE accounts, transactions, wealth_holdings, asset_snapshots, categories; 开启实时推送。

7. 防休眠与自动快照
   - 编写 SQL 函数 record_daily_asset_snapshot()，并提供 .github/workflows/daily_snapshot.yml 定时任务模板（每天凌晨触发一次快照写入，既沉淀历史净值曲线，也防止 Supabase 免费实例因连续 7 天无访问而暂停）。

## 4. 核心业务计算逻辑
- 定期存款按天预估滚息：
  - 公式：accruedInterestCents = (principalCents * annualRateBps * elapsedDays / 10000 / 365).round()
  - 看板提供「总资产含定存预估应计利息」开关。
- 净值型银行理财一键批量校准：
  - 提供专属校准页，列出所有 status = 'active' 的理财产品及上次校准时间；
  - 用户输入银行 App 显示的最新市值（元转分），系统自动计算 deltaCents = newValueCents - oldValueCents；
  - 通过 RPC 原子更新 wealth_holdings.current_value_cents、accounts.balance_cents 与 last_calibrated_at，并生成一条 valuation_adjust 记录（不污染日常消费支出）。
- 到期预警：计算 maturity_date - today，未来 7 天标红置顶，30 天内橙色提示。

## 5. 分阶段交付与验收标准（每阶段结束必须汇报并等我确认）
- Phase 1（云端底座、鉴权与跨端壳层）：
  - 输出 supabase/schema.sql（含 RPC 事务、RLS 与 Realtime 配置）和 .env.example / .gitignore 更新；
  - 接入 supabase_flutter、fl_chart、邮箱登录页、money_utils.dart、app_theme.dart；
  - 用 LayoutBuilder 搭建窄屏（底部导航 + FAB）与宽屏（左侧 NavigationRail）响应式框架。
- Phase 2（账户、流水与实时同步 + 老备份迁移）：
  - 迁移分类管理（软删除/排序）、收支记账（自动聚焦、网格选分类、编辑复用页）、明细筛选（日期/类型/分类/关键词）；
  - 新增 accounts 管理与 transfer 内部转账 RPC；
  - 实现旧版 bookkeeping_backup_*.json 导入迁移工具（统一使用 file_selector，整数 id 映射为 UUID）；
  - 接入 Supabase Realtime 监听，实现手机端与 Chrome Web 端双向无刷新秒级同步。
- Phase 3（存款与理财专属模块）：
  - 实现定存/大额存单卡片与按天计息进度条；
  - 实现银行理财一键批量校准页；
  - 实现到期日历与 7/30 天临期预警列表。
- Phase 4（实时资产看板、统计与全量备份）：
  - 首页驾驶舱展示 4 大指标卡（总资产、净资产、可用流动资金、本月净现金流）及 fl_chart 历史资产折线图、资产类别/银行分布饼图；
  - 迁移原规划 statistics 页（分类排行、近 7 天支出、近 12 个月收支结余）；
  - 提供新版全量 JSON / CSV 导出备份（基于 file_selector）与每日快照 GitHub Actions 工作流；
  - 修改 Android 应用名称为「轻账本」或「Bookkeeping」。
- 每阶段必检门禁：
  - flutter analyze 必须 0 error；
  - 补充并运行 flutter test，至少覆盖：money_utils 字符串与整数分互转、转账前后总资产不变、还信用卡净资产不变、定存按天计息精度、理财校准差额（正/负/零）。