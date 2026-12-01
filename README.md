# CGQ-ACO

CGQ-ACO 是用于移动机器人路径规划的置信度引导蚁群优化算法。实现包含 Q-learning 置信度引导的信息素初始化、选择性挥发、可改进余量引导和 TC-LVDP 路径精修。

## 快速运行

在 MATLAB 中将当前文件夹切换到仓库根目录，然后运行：

```matlab
result = run_demo();
```

示例用固定随机种子生成一张连通地图，并运行传统 ACO 和完整的 CGQ-ACO。第一次运行可用示例检查程序与依赖。仓库中的示例使用 `smoke` 配置，与论文实验的地图和运行参数不同。

运行结果保存在 `output/demo/`。包含汇总 CSV、逐次运行 CSV、完整 MATLAB 结果和示例图。程序的 `result` 中可读取：

- `result.details(1).Traditional`：传统 ACO 的搜索结果。
- `result.details(1).QACO`：精修前的蚁群搜索结果。
- `result.details(1).QACO.TCLVDP`：完整 CGQ-ACO 的路径、长度和收敛记录。路径节点编号按行从 1 开始。

## 文件说明

- `run_qaco_vs_original_multimap.m`：主程序，包含 Q 表训练、信息素初始化、挥发和可改进余量引导。
- `refine_path_global_visibility.m`：TC-LVDP 路径精修。
- `apply_q_confidence_gate.m` 和 `transition_temperature_probabilities.m`：主程序调用的辅助函数。
- `file_sha256.m`：主程序用于核验指定地图文件的辅助函数。

示例使用八邻域的点机器人地图。`run_demo` 显式启用 `record_only`，由 TC-LVDP 记录精修路径，蚁群搜索仍基于原始路径更新信息素。
