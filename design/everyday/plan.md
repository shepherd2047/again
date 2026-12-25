# Again 交付计划

目标是让开发者按页面编号找到画面、尺寸、触发条件、返回路径和验收结果。按产品地图及现有 SwiftUI 功能核对，范围是 iPhone 静态设计与开发交接。

1. 盘点 Train、Workout、Summary、History、Progress、模板、选择器和设置。确定冲突时的依据。
2. 在 402 × 874 pt 重画主路径，保留 W1–W4、H1–H4 的精细行为和标注。补齐浮层、异常和空状态。
3. 建立可复用的深色、窄屏、大字布局，输出逐层尺寸与字体，逐项写明数据规则与代码改造点。
4. 批量检查溢出、遮挡、触控尺寸及文件引用，抽看导出稿。记录未经过 App 验证的事项。

静态交付结束条件是页面索引可打开、适配检查有记录、未决实现有验收方法。模拟器与真机测试单列。

## 本轮结果

- [x] 以现有设计和应用分支的数据规则核对范围，发布 D01、D02、D03 三批交接。
- [x] D01–D06 共 144 个编号状态、36 组默认图、3 组适配示例、7,188 条图层记录。区分模板与训练、活动记录与历史、可比较和不可比较的指标。
- [x] 3 种尺寸 × 2 种外观 × 2 档字号，合计 1,728 次页面布局检查，详见 [结果](checks.md)。浏览器使用演示数据，不能证明系统控件和原生交互已通过验收。
- [ ] 等实现提交后按 [验收清单](implementation.md) 复查，问题回 [#71](https://github.com/shepherd2047/again/issues/71)。

## 复现

本地浏览只需打开 atlas.html 并保留同目录样式、脚本和两张概念图。重新出图使用 macOS、Node 22、Google Chrome 和 playwright-core 1.66.1。在 design/everyday 目录执行以下命令。临时依赖不进版本库。

```sh
npm install --prefix .render-tools --no-audit --no-fund playwright-core@1.66.1
NODE_PATH=.render-tools/node_modules node render.cjs
```

导出会更新 boards、index.md、atlas-frames.csv 与 checks.md。发生布局告警时程序返回非零。字体度量会随系统和浏览器变化，提交前复查导出的 PNG 与数据差异。
