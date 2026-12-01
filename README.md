# CGQ-ACO

**面向移动机器人全局路径规划的置信度引导蚁群优化算法**

Confidence-Guided Q-ACO for mobile robot path planning

[快速运行](#快速运行) · [算法思路](#算法思路) · [如何读取结果](#如何读取结果) · [English](#english-overview)

## 项目简介

CGQ-ACO 在已知地图中为移动机器人规划从起点到终点的路线。传统蚁群算法通常从均匀的信息素开始，搜索初期对候选方向的引导较弱。逐格搜索得到的路径也可能在可直行的地段留下多余节点。CGQ-ACO 用预先学习得到的方向信息引导搜索，找到可行路线之后再判断哪些方向还有缩短路径的空间，并在满足通行与转弯要求的前提下精修路径。

在布局已知的车间或仓库中，可以把设备、货架和通道标在地图上，再为不同的取货点和送货点生成参考路线。精修后的路线可作为轨迹生成模块的输入，便于后续按车身尺寸、安全间距和转弯半径确定实际走法。

## 路径示例

![同一次示例运行的原始搜索路径与 TC-LVDP 精修路径](docs/demo-paths.png)

左图是用于精修的原始搜索路径，右图是同一次运行记录的精修路径。黑色栅格为障碍。精修会检查哪些节点之间可以直接通行，沿原路径顺序跳过多余节点。

## 算法思路

| 改进 | 在路径规划中起什么作用 |
| --- | --- |
| **Q-learning 置信度引导** | 提前给各节点的候选方向打分。同一节点的最优和次优方向差距明显时，加强对高分方向的引导。差距较小时，初始信息素分配更均衡。 |
| **选择性挥发** | 搜索前期，让引导得分较高的方向保留更多信息素。随着迭代推进，各方向的挥发率逐步回到相同的基准值。 |
| **可改进余量引导** | 找到可行路线后，将已走距离、下一步长度和预计剩余距离相加，与当前最短的原始路径比较，优先尝试还有缩短空间的方向。 |
| **TC-LVDP 路径精修** | 原始最优路径更新时，比较按节点顺序直连的方案。优先保留较短的可通行路线，并将转弯次数控制在对应原路径以内。 |

示例采用八邻域栅格和点机器人模型。程序独立保存精修路径，蚁群仍按搜索得到的原始路径更新信息素。

## 快速运行

示例已在 **MATLAB R2025a** 验证。可以克隆仓库，也可以从 GitHub 的 **Code** 菜单下载 ZIP。

~~~bash
git clone https://github.com/XianYangYang-Coder/CGQ-ACO.git
~~~

在 MATLAB 中进入仓库根目录，运行下列命令。

~~~matlab
result = run_demo();
~~~

[示例入口](run_demo.m)使用固定随机种子生成一张连通地图，在同一张图上运行传统 ACO 和完整的 CGQ-ACO。一键示例采用缩短的运行设置，便于检查程序和查看路线。

## 如何读取结果

运行结果保存在 `output/demo/`。其中有逐地图汇总、逐次运行记录、MAT 文件和图。完整算法的精修记录可在 MATLAB 中这样读取。

~~~matlab
refined = result.details(1).QACO.TCLVDP.runs{1};
refined.bestLength
refined.turnCount
~~~

`refined.bestPath` 是精修后的路径，节点编号从 1 开始，按行排列。下面的代码把编号转换成地图上的行、列坐标。

~~~matlab
nodes = refined.bestPath(:);
nCols = size(result.maps(1).Grid, 2);
pathRC = [floor((nodes - 1) / nCols) + 1, mod(nodes - 1, nCols) + 1];
~~~

| 记录 | 内容 |
| --- | --- |
| `result.details(1).Traditional` | 传统 ACO 的路径和收敛记录 |
| `result.details(1).QACO` | CGQ-ACO 在八邻域上搜索得到的原始路径 |
| `result.details(1).QACO.TCLVDP` | 精修路径、长度、转弯次数和各代记录 |

## 代码入口

- [`run_demo.m`](run_demo.m) 生成示例地图并运行完整流程。
- [`run_qaco_vs_original_multimap.m`](run_qaco_vs_original_multimap.m) 实现 Q 表训练、信息素初始化和更新、路径搜索。
- [`refine_path_global_visibility.m`](refine_path_global_visibility.m) 检查节点间的直连可行性，按长度与转弯要求精修路径。
- [`apply_q_confidence_gate.m`](apply_q_confidence_gate.m)、[`transition_temperature_probabilities.m`](transition_temperature_probabilities.m) 和 [`file_sha256.m`](file_sha256.m) 是主程序的辅助函数。

## English Overview

CGQ-ACO is a MATLAB implementation of global path planning for a mobile robot on a known occupancy grid. It uses Q-learning to guide the initial pheromone distribution, adjusts evaporation during early iterations, and prioritizes directions with room to shorten the current route. TC-LVDP then checks direct connections between existing path nodes and refines the route without adding turns relative to its source path.

Run `result = run_demo();` from the repository root in MATLAB. The example uses a fixed random seed and saves its paths and run records under `output/demo/`.

## 开源许可

本项目采用 [MIT 许可证](LICENSE)。
