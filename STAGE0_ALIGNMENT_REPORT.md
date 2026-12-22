# 现状评估与重构对齐报告（阶段 0）

> 生成时间：2026-12-21  
> 对齐基准：[REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md)  
> 约束状态：仅执行只读排查与基线校验，**未修改任何源码、未创建分支**。

---

## 0. 环境与基线校验结果

| 检查项 | 现状 |
| --- | --- |
| Git 状态 | 当前位于 `main`（最新提交 `44274f8 feat: complete local bookkeeping app`），工作区仅存在未跟踪文件 [REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md) |
| Flutter / Dart | Flutter `3.44.6`（`channel stable`） / Dart `3.12.2` |
| `pubspec.yaml` 核心依赖 | `provider: ^6.1.5+1`、`intl: ^0.20.3`、`sqflite: ^2.4.3`、`path: ^1.9.1`、`file_selector: ^1.1.0`、`flutter_file_dialog: 3.3.1`（精确锁定）、`cupertino_icons: ^1.0.8` |
| `pubspec.yaml` 开发依赖 | `flutter_test`、`flutter_lints: ^6.0.0` |
| 尚缺目标依赖 | `supabase_flutter`（稳定版 `^2.x`）、`fl_chart` |
| `flutter analyze` | **通过**（`No issues found!`，耗时 `4.4s`） |
| `flutter test` | **通过**（9/9 全部通过） |
| 现有测试文件 | [backup_repository_test.dart](file:///e:/demo/bookkeeping/test/backup_repository_test.dart)（2）、[statistics_provider_test.dart](file:///e:/demo/bookkeeping/test/statistics_provider_test.dart)（1）、[transaction_filter_test.dart](file:///e:/demo/bookkeeping/test/transaction_filter_test.dart)（2）、[transaction_formatters_test.dart](file:///e:/demo/bookkeeping/test/transaction_formatters_test.dart)（3）、[transaction_provider_test.dart](file:///e:/demo/bookkeeping/test/transaction_provider_test.dart)（1） |
| `test/` 覆盖缺口 | 无 `Category` 相关测试、无 `parseAmountToCents('0')` 边界测试、无备份类型错配校验测试、无数据库/Widget 测试 |

已完整读取范围：[REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md)、[pubspec.yaml](file:///e:/demo/bookkeeping/pubspec.yaml)、`lib/` 全部 21 个 Dart 文件、`test/` 全部 5 个测试文件、根目录三份规划 PDF（共 39 页）、[.gitignore](file:///e:/demo/bookkeeping/.gitignore)、[analysis_options.yaml](file:///e:/demo/bookkeeping/analysis_options.yaml)、[.flutter-plugins-dependencies](file:///e:/demo/bookkeeping/.flutter-plugins-dependencies) 及各端平台配置文件。

---

## 1. 三份规划 PDF 功能实现度对照

> 三份原规划 PDF：[记账 APP 开发任务规划.pdf](file:///e:/demo/bookkeeping/记账%20APP%20开发任务规划.pdf)（9 页）、[Flutter 本地记账 APP 开发规划.pdf](file:///e:/demo/bookkeeping/Flutter%20本地记账%20APP%20开发规划.pdf)（13 页）、[Flutter 本地记账 APP 后续功能开发规划.pdf](file:///e:/demo/bookkeeping/Flutter%20本地记账%20APP%20后续功能开发规划.pdf)（17 页）。

| 规划来源 | 功能项 | 状态 | `lib/` 现状与差异 |
| --- | --- | --- | --- |
| PDF 1（MVP） | SQLite `bookkeeping.db` 初始化、默认分类（支出 9 + 收入 5） | 已实现 | [app_database.dart](file:///e:/demo/bookkeeping/lib/core/database/app_database.dart)（`version: 2`，含外键 `PRAGMA foreign_keys = ON` 与 `idx_transactions_occurred_at` 索引） |
| PDF 1（MVP） | 整数「分」存储与 `intl` 时间格式化 | 已实现（有小缺口） | [transaction_formatters.dart](file:///e:/demo/bookkeeping/lib/features/transaction/transaction_formatters.dart)；但 `parseAmountToCents` 未在工具层拦截 `<= 0`（`'0'` / `'0.00'` 返回 `0`），目前依赖 UI validator 拦截 |
| PDF 1（MVP） | 首页 4 指标 + 最近 5 条 + 「记一笔」FAB | 已实现 | [home_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/home_page.dart)；但卡片仍是 2×2 等宽网格，未做 PDF 3 建议的「本月结余主卡」层级布局；最近记录不可点击编辑 |
| PDF 1（MVP） | 明细页倒序列表 + 删除前确认 | 已实现 | [transaction_list_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/transaction_list_page.dart) |
| PDF 1（MVP） | `TransactionProvider` 状态管理 | 已实现 | [transaction_provider.dart](file:///e:/demo/bookkeeping/lib/features/transaction/providers/transaction_provider.dart) |
| PDF 2（阶段一：记账够快） | 自动聚焦、默认支出、数字/小数点限制、网格分类、快捷金额 `10/20/50/100`、日期时间选择 | 已实现 | [add_transaction_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/add_transaction_page.dart)（4 列网格，含 `showDatePicker` + `showTimePicker`） |
| PDF 2（阶段二：统计够清楚） | 统计页（本月收支结余、分类支出排行、近 7 天每日支出、近 12 个月收支） | 已实现（纯列表） | [statistics_page.dart](file:///e:/demo/bookkeeping/lib/features/statistics/pages/statistics_page.dart)；**未实现** `fl_chart` 饼图/柱状图/折线图（原规划标为可选） |
| PDF 2（阶段三：数据不会丢） | JSON 导出/导入、格式校验、事务覆盖恢复、二次确认清空 | 已实现 | [backup_repository.dart](file:///e:/demo/bookkeeping/lib/features/settings/repositories/backup_repository.dart)、[settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart)；未采用 PDF 建议的 `file_picker` / `path_provider` / `share_plus`，实际混用了 `flutter_file_dialog`（导出）和 `file_selector`（导入） |
| PDF 3（阶段一：分类管理） | 软删除字段、增删改查、排序（上/下移）、重名校验、设置页入口 | 已实现（有小缺口） | [category_manage_page.dart](file:///e:/demo/bookkeeping/lib/features/category/pages/category_manage_page.dart)；**差异**：无拖拽排序（仅上/下移按钮）；未编辑/展示 `icon`；`_delete()` 忽略返回的错误文案；`provider.isLoading && provider.expense.isEmpty` 只判空支出列表；`AddTransactionPage` 无直达分类管理入口，且编辑已软删分类的记录时会静默替换为首个启用分类 |
| PDF 3（阶段二：明细筛选） | 预设时段（本月/上月/近3月/全部）、类型、分类、备注关键词、清空筛选、汇总栏 | 部分实现 | [transaction_list_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/transaction_list_page.dart)；**未实现**：自定义日期范围选择器（`showDateRangePicker`）；关键词输入不实时触发（需回车或点搜索图标）；分类下拉仅在 `initState` 加载一次 |
| PDF 3（阶段三：编辑记录） | 复用 `AddTransactionPage` 编辑、软删除 `transactions.is_deleted`、更新 `updated_at` | 已实现（有小缺口） | [add_transaction_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/add_transaction_page.dart)、[transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart)；**未实现**：「最近删除恢复」功能（原规划可选） |
| PDF 3（阶段四：外观优化） | Light Theme、基础空状态与错误提示 | 部分实现 | [app_theme.dart](file:///e:/demo/bookkeeping/lib/shared/themes/app_theme.dart) 仅含 `lightTheme`，**未实现** `darkTheme`（[main.dart](file:///e:/demo/bookkeeping/lib/main.dart) 也未配置 `darkTheme`） |
| PDF 3（阶段四：外观优化） | 防误触删除（长按菜单或滑动删除） | 未实现 | [transaction_list_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/transaction_list_page.dart#L264-L268) 仍将删除按钮直接放在列表项右侧（仅有确认弹窗） |
| PDF 3（阶段四：外观优化） | Android 应用名修改 | 已实现（计划书可勘误） | [AndroidManifest.xml](file:///e:/demo/bookkeeping/android/app/src/main/AndroidManifest.xml#L3) 已设为 `android:label="轻账本"`（但其他端与 `MaterialApp.title` 未统一，见第 6 节） |
| PDF 3（阶段四：外观优化） | 自定义 App 图标（`flutter_launcher_icons`） | 未实现 | 仍使用默认 `@mipmap/ic_launcher`，未引入图标生成工具 |
| PDF 1-3 历史禁止项（本次升格） | 登录鉴权、云后端、实时同步、多端响应式、账户/转账/定存/理财/快照 | 未实现 | 已由 [REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md) 明确覆盖旧约束，将在 Phase 1–4 实施 |

---

## 2. 现有模型、Repository 与 Provider 接口盘点

### 2.1 Category 模块

- **模型** [category_model.dart](file:///e:/demo/bookkeeping/lib/features/category/models/category_model.dart) — `CategoryModel`
  - 字段：`int? id`、`String name`、`String type`（`'income' | 'expense'`）、`String? icon`、`int sortOrder = 0`、`bool isDeleted = false`、`DateTime createdAt`
  - 缺口：无 `updatedAt`、无 `userId`；`id` 需从 `int?` 迁移为 `String`（UUID）
  - 序列化：`fromMap(Map<String, Object?>)`（`is_deleted` 按 `int` `1` 转 `bool`）、`toMap()`（`is_deleted` 转 `0/1`）
- **Repository** [category_repository.dart](file:///e:/demo/bookkeeping/lib/features/category/repositories/category_repository.dart) — `CategoryRepository`
  - 构造：`CategoryRepository({AppDatabase? appDatabase})`
  - 接口：`getActiveCategoriesByType(String type)`、`getByType(String type)`（别名）、`getAllActiveCategories()`、`getExpenseCategories()`、`getIncomeCategories()`、`createCategory({required String name, required String type}) -> Future<int>`、`updateCategory(int id, String name, String type) -> Future<void>`、`softDeleteCategory(int id) -> Future<void>`、`updateCategorySortOrder(List<int> orderedIds) -> Future<void>`
  - 说明：重名检查抛出 `StateError('同一类型下已存在该分类')`；未校验空名称（仅 UI 校验）；不支持设置 `icon`
- **Provider** [category_provider.dart](file:///e:/demo/bookkeeping/lib/features/category/providers/category_provider.dart) — `CategoryProvider`
  - 状态：`List<CategoryModel> income`、`List<CategoryModel> expense`、`bool isLoading`、`Object? error`
  - 接口：`byType(String type)`、`load()`、`create(String name, String type) -> Future<String?>`、`rename(CategoryModel item, String name) -> Future<String?>`、`delete(CategoryModel item) -> Future<String?>`、`move(String type, int from, int to) -> Future<void>`
  - 耦合隐患：[add_transaction_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/add_transaction_page.dart#L23) 与 [transaction_list_page.dart](file:///e:/demo/bookkeeping/lib/features/transaction/pages/transaction_list_page.dart#L26) 绕过 `CategoryProvider` 直接实例化了 `CategoryRepository()`，重构时应统一收口

### 2.2 Transaction 模块

- **模型** [transaction_model.dart](file:///e:/demo/bookkeeping/lib/features/transaction/models/transaction_model.dart) — `TransactionModel`
  - 字段：`int? id`、`String type`、`int categoryId`（非空）、`int amountCents`、`String? note`、`DateTime occurredAt`、`DateTime createdAt`、`DateTime updatedAt`、`String? categoryName`、`bool isDeleted = false`
  - 缺口：缺少 `fromAccountId`、`toAccountId`、`direction`；`id`/`categoryId` 需迁移为 UUID（且 `categoryId` 需可空以支持 `transfer` / `valuation_adjust`）；`isExpense => type == 'expense'` 无法区分 4 种流水类型（UI 侧会把新类型误显示为绿色收入）；`copyWith` 无法将 `note` 置空
- **筛选模型** [transaction_filter.dart](file:///e:/demo/bookkeeping/lib/features/transaction/models/transaction_filter.dart) — `TransactionFilter` / `FilterSummary`
  - `TransactionFilter`：`DateTime? startDate`、`DateTime? endDate`、`String? type`、`int? categoryId`、`String? keyword`（`copyWith` 缺 `clearStartDate` / `clearEndDate`）
  - `FilterSummary`：`int incomeCents`、`int expenseCents`、`int get balanceCents => incomeCents - expenseCents`
- **Repository** [transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart) — `TransactionRepository` & `TransactionSummary`
  - `TransactionSummary`：`todayExpenseCents`、`monthExpenseCents`、`monthIncomeCents`、`monthBalanceCents`
  - 接口：`add(TransactionModel) -> Future<int>`、`getRecent({int limit = 5})`、`getAll()`、`delete(int id)`（软删除）、`softDeleteTransaction(int id)`、`updateTransaction(TransactionModel)`、`getTransactionById(int id)`、`getTransactionsByFilter(TransactionFilter)`、`getSummaryByFilter(TransactionFilter)`、`getSummary({DateTime? now})`
  - **关键隐患**：
    1. [transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart#L24-L28) 使用 `INNER JOIN categories`，新增无分类的 `transfer` / `valuation_adjust` 后会被漏查，必须改为 `LEFT JOIN`；
    2. [transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart#L134-L138) 中 `if (row['type'] == 'income') income = value; else expense = value;` 会把 `transfer` / `valuation_adjust` **误计入支出**，必须改为 `else if (row['type'] == 'expense')`
- **Provider** [transaction_provider.dart](file:///e:/demo/bookkeeping/lib/features/transaction/providers/transaction_provider.dart) — `TransactionProvider`
  - 状态：`summary`、`recentTransactions`、`allTransactions`、`error`、`isLoading`、`isSaving`、`filter`（默认本月）、`filterSummary`
  - 接口：`loadAll()`、`applyFilter(TransactionFilter)`、`addTransaction(TransactionModel)`、`deleteTransaction(int id)`、`updateTransaction(TransactionModel)`
  - **关键隐患**：`loadAll()` 直接拉取全量覆盖 `allTransactions`（忽略 `filter`）；`deleteTransaction` / `updateTransaction` 串行调用 `loadAll()` + `applyFilter(filter)` 造成重复查询与闪屏；`addTransaction` 未刷新 `filterSummary`

### 2.3 Statistics 与 Backup 模块（附带核查）

- **Statistics**：
  - [statistics_models.dart](file:///e:/demo/bookkeeping/lib/features/statistics/models/statistics_models.dart)：`CategoryExpenseStat`、`DailyExpenseStat`、`MonthlyFinanceStat`、`StatisticsSnapshot`
  - [statistics_repository.dart](file:///e:/demo/bookkeeping/lib/features/statistics/repositories/statistics_repository.dart)：`getStatistics({DateTime? now})`
  - [statistics_provider.dart](file:///e:/demo/bookkeeping/lib/features/statistics/providers/statistics_provider.dart)：`snapshot`、`error`、`isLoading`、`load()`
  - **时区与排序隐患**：当前 SQL 用 `substr(occurred_at, 1, 10)` 和 `substr(occurred_at, 1, 7)` 截取无时区本地 ISO 8601 字符串。迁移到 Supabase `TIMESTAMPTZ`（UTC 存储）后必须按**本地时区边界**转 UTC 查询或本地时区分桶，避免东八区 `00:00–08:00` 记录落错天/月；另 `dailyExpenses` 为升序而 `monthlyFinances` 为降序，图表渲染时需统一排序方向
- **Backup**：
  - [backup_repository.dart](file:///e:/demo/bookkeeping/lib/features/settings/repositories/backup_repository.dart)：`BackupRepository`、`BackupExport`、`BackupFormatException`
  - 接口：`createBackup()`（输出 `bookkeeping_backup_yyyyMMdd_HHmmss.json`）、`importBackupBytes(List<int> bytes)`、`clearTransactions()`
  - 注意：[settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart#L90-L95) 导入成功后未刷新 `CategoryProvider`

---

## 3. `flutter_file_dialog` 调用排查与全平台收敛方案

### 3.1 调用位置清单

`flutter_file_dialog`（版本 `3.3.1`）在全仓库**仅 1 处文件**引入并调用：

| 文件 | 行号 | 代码 |
| --- | --- | --- |
| [settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart#L3) | L3 | `import 'package:flutter_file_dialog/flutter_file_dialog.dart';` |
| [settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart#L27-L33) | L27–L33 | `_exportBackup()` 中调用 `FlutterFileDialog.saveFile(params: SaveFileDialogParams(...))` |

同文件 `_importBackup()`（[settings_page.dart](file:///e:/demo/bookkeeping/lib/features/settings/pages/settings_page.dart#L44-L48)）**已使用** `file_selector` 的 `openFile(...)`。

### 3.2 插件平台覆盖对比（来自 [.flutter-plugins-dependencies](file:///e:/demo/bookkeeping/.flutter-plugins-dependencies)）

| 插件 | Android | iOS | macOS | Windows | Linux | Web |
| --- | :---: | :---: | :---: | :---: | :---: | :---: |
| `flutter_file_dialog 3.3.1` | ✓ | ✓ | ✗ | ✗ | ✗ | ✗ |
| `sqflite 2.4.3` | ✓ | ✓ | ✓ | ✗ | ✗ | ✗ |
| `file_selector 1.1.0` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |

### 3.3 收敛方案

1. 抽离跨端文件读写服务（如 `lib/core/utils/file_io_service.dart`），封装 `pickJsonFile()` 与 `saveFileBytes(fileName, bytes, mimeType)`。
2. 导出统一改为 `file_selector` 的 `getSaveLocation(suggestedName:, acceptedTypeGroups:)` + `XFile.fromData(bytes, mimeType:, name:).saveTo(path)`（Web 端触发浏览器下载，桌面端弹出保存对话框）。
3. 从 [pubspec.yaml](file:///e:/demo/bookkeeping/pubspec.yaml#L42) 移除 `flutter_file_dialog` 依赖，消除移动端专属耦合。
4. **实测注意点**：实施 Phase 4 导出功能时，需在 Android/iOS 实测当前 `file_selector_android 0.5.2+8` / `file_selector_ios 0.5.3+5` 对 `getSaveLocation` 的支持情况；若任一移动端抛未实现异常，再在服务层用平台判断做隔离降级，不污染 Web / 桌面构建。

---

## 4. `sqflite` 读写盘点与跨端兼容方案

### 4.1 当前 `sqflite` 全部调用点

| 文件 | 承担的读写职责 |
| --- | --- |
| [app_database.dart](file:///e:/demo/bookkeeping/lib/core/database/app_database.dart) | 打开/创建 `bookkeeping.db`、v1→v2 迁移（补 `is_deleted`）、外键启用、插入默认分类 |
| [category_repository.dart](file:///e:/demo/bookkeeping/lib/features/category/repositories/category_repository.dart) | `categories` 查询、重名检查、新增、改名、软删除、事务批量更新 `sort_order` |
| [transaction_repository.dart](file:///e:/demo/bookkeeping/lib/features/transaction/repositories/transaction_repository.dart) | `transactions` + `categories` 联表查询、筛选汇总、`SUM` 统计、新增、编辑、软删除 |
| [statistics_repository.dart](file:///e:/demo/bookkeeping/lib/features/statistics/repositories/statistics_repository.dart) | 本月汇总、分类支出排行、近 7 天支出、近 12 个月收支趋势 |
| [backup_repository.dart](file:///e:/demo/bookkeeping/lib/features/settings/repositories/backup_repository.dart) | 导出全量 `categories` / `transactions`、事务清空覆盖导入、清空 `transactions` |

### 4.2 切换为云端 Repository 后如何兼容 Web / Windows / Linux

- `sqflite 2.4.3` **不支持** Web、Windows、Linux；只要运行链路触达 `AppDatabase.instance.database` 就会报错。
- **方案 A（推荐：彻底云端化，零跨端插件包袱）**
  - 将 `CategoryRepository`、`TransactionRepository`、`StatisticsRepository`、`BackupRepository` 全部切换为 Supabase（PostgREST / RPC / Realtime），业务层不再引用 `sqflite` 或 `AppDatabase`。
  - 从 [pubspec.yaml](file:///e:/demo/bookkeeping/pubspec.yaml) 移除 `sqflite`（确认无他用后一并清理 `path`），移除 `AppDatabase`。
  - 既有单机 SQLite 数据先在旧 App 导出为 `bookkeeping_backup_*.json`，再通过新版迁移器导入 Supabase；六端（Android / iOS / macOS / Windows / Linux / Web）共用同一套纯 Dart + `supabase_flutter` 实现，避免 `dart:io` 破坏 Web 编译。
- **方案 B（备选：保留移动端本地库只读导入）**
  - 仅在 Android/iOS/macOS 通过条件导入（`if (dart.library.io)` + 运行时平台判断）隔离本地 SQLite 读取器；Web/Windows/Linux 返回空实现，统一走 JSON 导入。

---

## 5. 旧版 JSON 备份导入 Supabase 字段与 ID 映射方案

### 5.1 旧版 JSON 结构（来源：[backup_repository.dart](file:///e:/demo/bookkeeping/lib/features/settings/repositories/backup_repository.dart#L27-L186)）

```json
{
  "app_version": "1.0.0",
  "exported_at": "2026-07-11T15:30:00.000",
  "categories": [
    {
      "id": 1,
      "name": "餐饮",
      "type": "expense",
      "icon": null,
      "sort_order": 0,
      "is_deleted": 0,
      "created_at": "2026-07-11T10:00:00.000"
    }
  ],
  "transactions": [
    {
      "id": 1,
      "type": "expense",
      "category_id": 1,
      "amount_cents": 1250,
      "note": "午饭",
      "occurred_at": "2026-07-11T12:00:00.000",
      "created_at": "2026-07-11T12:01:00.000",
      "updated_at": "2026-07-11T12:01:00.000",
      "is_deleted": 0
    }
  ]
}
```

### 5.2 字段映射明细

#### `categories`（旧版 → `public.categories`）

| 旧版 JSON 字段 | Supabase 目标字段 | 转换与映射规则 |
| --- | --- | --- |
| `id` (`int`) | `id` (`UUID`) | 生成确定性 UUID v5（建议种子：`user_id + ':category:' + legacy_id`），同时也可按需匹配已有同名未删分类；在内存保留 `Map<int, String> categoryIdMap` 供流水外键引用 |
| — | `user_id` (`UUID`) | 当前登录用户 `auth.uid()` |
| `name` (`String`) | `name` (`TEXT`) | `trim()` |
| `type` (`'income' \| 'expense'`) | `type` (`TEXT`) | 原样映射，满足 CHECK 约束 |
| `icon` (`String?`) | `icon` (`TEXT`) | 原样映射 |
| `sort_order` (`int`) | `sort_order` (`INT`) | 原样映射 |
| `is_deleted` (`0 \| 1`) | `is_deleted` (`BOOLEAN`) | `== 1` 转 `bool`（缺省按 `0 -> false`） |
| `created_at`（ISO String） | `created_at` (`TIMESTAMPTZ`) | 若无时区偏移，按迁移设备本地时区 `DateTime.parse` 后转 `toUtc().toIso8601String()` |
| — | `updated_at` (`TIMESTAMPTZ`) | 旧表无此字段，默认取转换后的 `created_at` |

#### `transactions`（旧版 → `public.transactions`）

| 旧版 JSON 字段 | Supabase 目标字段 | 转换与映射规则 |
| --- | --- | --- |
| `id` (`int`) | `id` (`UUID`) | 生成确定性 UUID v5（建议种子：`user_id + ':tx:' + legacy_id + ':' + exported_at`），防止重复导入产生脏记录 |
| — | `user_id` (`UUID`) | 当前登录用户 `auth.uid()` |
| `type` (`'income' \| 'expense'`) | `type` (`TEXT`) | 原样映射 |
| `category_id` (`int`) | `category_id` (`UUID`) | 经 `categoryIdMap[legacyCategoryId]` 查找 |
| — | `from_account_id` (`UUID?`) | `type == 'expense'` 时绑定迁移向导所选「默认活期账户」UUID，否则 `NULL` |
| — | `to_account_id` (`UUID?`) | `type == 'income'` 时绑定迁移向导所选「默认活期账户」UUID，否则 `NULL` |
| `amount_cents` (`int > 0`) | `amount_cents` (`BIGINT`) | 原样映射，严禁经过 `double` |
| — | `direction` (`TEXT?`) | 固定 `NULL`（旧版无 `valuation_adjust`） |
| `note` (`String?`) | `note` (`TEXT`) | `trim()`，空串转 `NULL` |
| `occurred_at`（ISO String） | `occurred_at` (`TIMESTAMPTZ`) | 无时区偏移时按本地时区解析后转 UTC ISO 8601 |
| `created_at`（ISO String） | `created_at` (`TIMESTAMPTZ`) | 同上 |
| `updated_at`（ISO String） | `updated_at` (`TIMESTAMPTZ`) | 同上 |
| `is_deleted` (`0 \| 1`) | `is_deleted` (`BOOLEAN`) | `== 1` 转 `bool`（缺省 `false`） |

### 5.3 安全迁移策略

1. **前置校验**：复用旧版 `_validateBackup` 逻辑（根节点字段、唯一正整数 ID、`categories` 非空、`category_id` 存在且类型匹配、`amount_cents > 0`），不合法则直接阻断且不写云端。
2. **预览确认与账户挂载**：导入前弹窗展示「待导入分类数 / 有效流水数 / 已删流水数 / 日期跨度」，由用户选择或新建一个 `cash_checking` 默认活期账户用于挂载历史流水，并提供开关「是否按历史有效流水重算该账户余额」（**默认关闭**，避免覆盖已核对好的银行真实余额）。
3. **原子性与幂等性**：通过 PostgreSQL RPC（如 `import_legacy_backup(...)`）在单事务内批量 `INSERT ... ON CONFLICT (id) DO NOTHING`，保证网络中断不产生半截数据、重复点击不翻倍记账。
4. **默认增量合并**：新版云端迁移采用**增量合并**，不清空已有账户/定存/理财/快照数据，与旧版单机「覆盖恢复」明确区分。
5. **保留软删除链条**：已软删的分类与流水保留 `is_deleted = true` 一并导入，避免历史记录外键断链，同时不污染活跃统计与分类选择器。

---

## 6. 关键平台配置与架构对齐隐患（额外发现）

1. **Android Release 缺失网络权限（阻断级）**
   - [AndroidManifest.xml](file:///e:/demo/bookkeeping/android/app/src/main/AndroidManifest.xml) **缺少** `<uses-permission android:name="android.permission.INTERNET"/>`（当前仅在 [debug/AndroidManifest.xml](file:///e:/demo/bookkeeping/android/app/src/debug/AndroidManifest.xml) 与 [profile/AndroidManifest.xml](file:///e:/demo/bookkeeping/android/app/src/profile/AndroidManifest.xml) 存在）。Phase 1 必须补充到 `main/AndroidManifest.xml`，否则 Android Release 包无法访问 Supabase。
2. **应用名称跨端不一致**
   - [AndroidManifest.xml](file:///e:/demo/bookkeeping/android/app/src/main/AndroidManifest.xml#L3) 已为 `android:label="轻账本"`（与 [REFACTOR_PLAN.md](file:///e:/demo/bookkeeping/REFACTOR_PLAN.md#L112) 描述有出入，Android 端无需重复改）。
   - 其他端待统一：[main.dart](file:///e:/demo/bookkeeping/lib/main.dart#L27) 为 `简易记账`；[web/index.html](file:///e:/demo/bookkeeping/web/index.html#L26) / [web/manifest.json](file:///e:/demo/bookkeeping/web/manifest.json#L2-L3) / [windows/runner/main.cpp](file:///e:/demo/bookkeeping/windows/runner/main.cpp#L30) / [linux/runner/my_application.cc](file:///e:/demo/bookkeeping/linux/runner/my_application.cc#L48) / [macos/Runner/Configs/AppInfo.xcconfig](file:///e:/demo/bookkeeping/macos/Runner/Configs/AppInfo.xcconfig#L8) 为 `bookkeeping`；[ios/Runner/Info.plist](file:///e:/demo/bookkeeping/ios/Runner/Info.plist#L10) 为 `Bookkeeping`。
3. **macOS Sandbox 权限缺失**
   - [DebugProfile.entitlements](file:///e:/demo/bookkeeping/macos/Runner/DebugProfile.entitlements) 与 [Release.entitlements](file:///e:/demo/bookkeeping/macos/Runner/Release.entitlements) 均缺少 `com.apple.security.network.client` 及 `com.apple.security.files.user-selected.read-write`。
4. **`.gitignore` 未忽略环境变量文件**
   - [.gitignore](file:///e:/demo/bookkeeping/.gitignore) 缺少 `.env` 与 `.env.*` 规则，Phase 1 需补充并保留 `.env.example`。
5. **`money_utils.dart` 与数据库约束边界**
   - 任务书要求 `money_utils.dart` 解析金额时拒绝 `<= 0` 或非法小数位；同时理财校准支持输入 `0`（全部赎回/清零），建议提供 `allowZero` 参数（默认 `false`）。
   - 当理财校准差额 `deltaCents == 0` 时，应**仅更新** `last_calibrated_at`，**不插入** `valuation_adjust` 记录，以免触发 `transactions.amount_cents CHECK (amount_cents > 0)` 约束报错。
6. **Android `applicationId` 与发布签名**
   - [build.gradle.kts](file:///e:/demo/bookkeeping/android/app/build.gradle.kts#L19) 仍为占位 `com.example.bookkeeping`，`release` 仍使用 `debug` 签名（个人自用可暂保持，正式分发前再单独调整）。
7. **定存计息公式边界**
   - `(principalCents * annualRateBps * elapsedDays / 10000 / 365).round()` 中，`elapsedDays` 需限制在 `[0, totalDays]`（起息前计 0，到期后封顶并标注已到期），避免出现负利息或无限滚息。

---

## 7. 待确认决策（确认后切分支进入 Phase 1）

1. **是否完全移除 `sqflite`？**（推荐：移除，全端统一走 Supabase Repository，旧数据经 JSON 导入）
2. **旧版 JSON 迁移余额策略**：默认是否**不改写**所选活期账户余额，仅在弹窗提供可选开关「按历史有效流水重算余额」？（推荐：默认不改写 + 增量合并）
3. **跨端应用名称**：是否将 `MaterialApp.title`、Web、Windows、Linux、iOS、macOS 标题一并统一为 `轻账本`？（推荐：统一）
4. **未跟踪文件处理**：切出 `feat/realtime-wealth-monitor` 后，是否将 `REFACTOR_PLAN.md` 与本报告一并提交？（推荐：保留在工作区，随 Phase 1 汇报再确认）

确认以上内容后，我将从 `main` 切出 `feat/realtime-wealth-monitor` 分支，开始执行 **Phase 1（云端底座、鉴权与跨端壳层）**。
