# Again · Everyday 实现交接

**请从 [留言板](board.md) 领取批次，在 [#71](https://github.com/shepherd2047/again/issues/71) 回执。** 新版按 [实现规格](implementation.md)、[逐屏索引](index.md) 和 [图层表](atlas-frames.csv) 开发。下文为旧版案例，旧 W1–4 对应新 W03–06，H1–4 对应新 H02、H07。

## 旧版案例

**W1–W4 / H1–H4 实现前必读**　[尺寸、字体与布局规格](iphone-spec.md) · [逐屏图层坐标表](iphone-frames.csv)

先跑通一场训练，再验收离开训练页后的状态。[旧六屏](everyday-preview.png)仅供风格参考，[导航](everyday-navigation-review.png)定入口，[产品地图](app-architecture.md)定页面关系。下列稿件补充局部行为。所有数值均为演示数据。画板上的编号和下方说明不进 App。

## 先做训练中的一组

以下两组以 **402 × 874 pt** 为主稿。

![休息中纠正已记录组](everyday-correction.png)

从 [WorkoutView.swift](../../Again/WorkoutView.swift) 的 tapSet、log、saveEdit、cancelEdit 和 [RestTimer.swift](../../Again/RestTimer.swift) 开始。按动作 ID 和组 ID 找记录。沿用现有数据格式。

1. 按[训练语义稿](everyday-training-clarifications.png)区分完成圈和数字。点未完成圈记录屏幕所示值，推进当前组。仅在设置允许时启动一次休息。点数字只编辑对应字段。
2. 复现上图。卧推第 3 组已完成，135 lb × 6。当前组是划船第 1 组。点 6，输入 0，原记录仍是 6，显示错误并禁用 Save。空值作为草稿保留。取消或下滑关闭恢复原值。
3. 改成 5 并保存。已完成仍为 3 组，划船仍选中，上次记录不变。训练时间增加 9 秒，休息同步减少 9 秒。编辑期间若休息到期，关闭面板后不再显示休息条。修改已完成组不走 log。
4. 继续到 4/5 组，按[结束与恢复](everyday-edge-states.png)检查失败重试、继续和保存。零组时沿用训练语义稿。仅保存成功后进入总结。

## 再验收历史

![同日两练与长列表](everyday-history-day.png)

[历史详情](../../Again/WorkoutDetailView.swift)以训练 ID 打开。主稿选中日期后保留完整月历，左右箭头切月。仅在窄屏收为周视图时，左右箭头切周。点月份可回到月历。两个点表示多次，读屏报实际场次。当天按开始时间倒序排列。选择 18:15 后，07:10 的训练独立保留。

动作名允许换行。第 1–9 组和第 10–20 组是同一列表的两个滚动位置。标题随滚动固定，范围按可见完整行更新。返回时恢复原日期和列表锚点。Show all workouts 清除日期筛选。

## 其余交互

- [动作选择](everyday-exercise-picker.png)保留调用方和多选顺序。创建后选中新动作，确认仅追加一次。取消创建恢复查询和筛选。训练与模板各自持有草稿。
- [记录类型](everyday-recording-types.png)让录入和历史共用单位。徒手省去重量，辅助重量标明辅助含义，距离与时间成对展示。不可比的记录省略进步结论。
- [管理](everyday-management.png)排序保留组 ID，撤销还原动作位置和组状态。导出失败可重试，关闭分享面板不等于导出成功。

## 尺寸与验收

新主稿 402 × 874 pt，左右各 22 pt，顶部预留 62 pt，底部预留 34 pt。灵动岛、状态栏、手势条仅作示意，实现时跟随系统安全区。旧六屏 390 × 844 pt 供参考。320 × 568 pt 的[纠错](everyday-compact.png)与[历史](everyday-history-density.png)仅用于窄屏检查。使用系统字号与等宽数字。正文 #101447，操作 #2037DE，次级字 #515778，当前组 #FFEBDE 配描边。可点击区域至少 44 × 44 pt。键盘和状态栏用系统组件，键盘弹起时优先保证字段、错误和保存可见。大字号将上次值拆行，参考[深色与大字号](everyday-accessibility-detail.png)。

以上是静态设计验收目标。实现后用模拟器或真机检查键盘避让、VoiceOver、后台计时、重启恢复及历史回读。对照截图使用演示数据。
