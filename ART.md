# 涛学 1.2 素材记录

## 校园和小橘

专注房间通过 SceneKit 从四份 TXM1 数据加载立体网格。金属、窗户、水面、枝叶、砖石、灯具和校名使用独立材质批次。选校卡片上的三张 JPEG 是从网格渲染的缩略图，只在进入场景之前使用。草稿纸抬头、校门标牌和选校卡片使用相同的校名笔形。

| 模型 | 三角形 | 参考资料 |
| --- | ---: | --- |
| 复旦邯郸 | 38,650 | [邯郸校门外观](https://commons.wikimedia.org/wiki/File:FuDanUni.jpg) |
| 交大徐汇 | 104,600 | [徐汇校门与石狮](https://commons.wikimedia.org/wiki/File:SJTU_Xuhui_Campus_Gate.JPG) |
| 浙大紫金港 | 42,896 | [紫金港南门](https://commons.wikimedia.org/wiki/File:South_Gate_of_Zhejiang_University_Zijingang_Campus.jpg) |
| 小橘 | 75,836 | 原创橘白幼猫。身体以连续距离场成形，使用 26 根骨骼、每个顶点最多四个关节权重，尾巴使用九节曲线骨链。 |

模型按公开照片和用户提供的微缩景观风格参考制作。照片未打包进应用。尺寸、路面、树木、道具与远处楼房有艺术化取舍，未经实地测绘。小橘使用程序着色的条纹、绒面纹理、立体五官和书本、铅笔模型。角色与动作均独立制作。

## 校名与校徽

使用校方展示的标准字，裁去多余留白并保留字迹轮廓。英文校名另行排版。校徽沿用原工程资源，作为抬头与水印。

| 学校 | 校名字样 | 校徽 |
| --- | --- | --- |
| 复旦大学 | [复旦大学标识系统](https://www.fudan.edu.cn/bsxt/list.htm) · [标准字原图](https://www.fudan.edu.cn/_upload/article/images/8b/14/0021a9024c508f60cebe54801f06/e7dbe702-22d8-4469-aa43-f72a20681a02.png) | [SVG 来源](https://upload.wikimedia.org/wikipedia/commons/4/44/Fudan_University_Logo.svg) |
| 上海交通大学 | [视觉形象识别系统 A2-03 标准字墨稿](https://vi.sjtu.edu.cn/index.php/articles/base/2) | [SVG 来源](https://upload.wikimedia.org/wikipedia/zh/d/d5/SJTU_emblem.svg) |
| 浙江大学 | [浙江大学校名](https://www.zju.edu.cn/xm/list.htm) · [原图](https://www.zju.edu.cn/_upload/tpl/0b/bf/3007/template3007/static/media/name.3c75b9de357a403a9e65.png) | [SVG 来源](https://upload.wikimedia.org/wikipedia/en/1/16/Zhejiang_University_Logo.svg) |

校徽、校名及相关标识的权利归各自权利人所有。公开的标识规范不代表院校背书或商业许可。对外分发前应核实校方要求。

## 本地资源制作

源文件位于 `ArtSource`，最终资源已放在 `Taoxue/Assets.xcassets`。Xcode 打包不依赖 Python 或 Blender。重新制作模型需要 Python、NumPy、SciPy、scikit-image 和 Pillow。预览脚本在 Blender 4.x 的 Cycles 中读取同一份数据。

```sh
python ArtSource/world.py
python ArtSource/orange.py
blender -b -P ArtSource/preview.py -- fdModel /tmp/handan.png -14 20
blender -b -P ArtSource/preview.py -- sjModel /tmp/xuhui.png -14 20
blender -b -P ArtSource/preview.py -- zjModel /tmp/zijingang.png -14 20
blender -b -P ArtSource/preview.py -- Orange /tmp/orange.png -5 6
```

网格数据为小端序。TXM1 后接四字节清单长度、JSON 清单和分批网格。每个顶点包括位置、法线、UV 与 RGBA，每个三角形由三个 32 位索引组成。骨骼批次还包含四路 16 位关节编号和浮点权重。读取规则见 `Mesh.swift`，绑定、材质与灯光见 `Stage.swift`。离线预览与 iOS 的光照、阴影、颜色和抗锯齿可能有差异。

## 1.2 新增信笺

- 南京大学的校名取自[南大标识](https://www.nju.edu.cn/ndgk/ndbs.htm)公开的[组合标识](https://www.nju.edu.cn/__local/F/7A/1D/91723945F34FAA0A9C67700CF8F_13B47AE2_E3A7.png)，盾形校徽使用[矢量文件](https://upload.wikimedia.org/wikipedia/en/6/6a/Nanjing_University_Logo.svg)等比例栅格化。
- 同济大学的校名取自[学校标识](https://www.tongji.edu.cn/xxgk1/xxbs1.htm)的[校名图](https://www.tongji.edu.cn/images/name.png)，校徽使用[矢量文件](https://upload.wikimedia.org/wikipedia/en/a/a4/Tongji_Uni_logo.svg)等比例栅格化。

两校仅增加信笺，保留原有三处专注场景。校徽与校名权利归原权利人所有。
