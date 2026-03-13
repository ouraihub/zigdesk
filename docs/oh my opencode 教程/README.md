# Oh My OpenCode 教程

本文档面向已经安装好 OpenCode，并准备把 `oh-my-opencode` 用起来的用户。

重点不是“它是什么”，而是三件更实用的事：

1. `oh-my-opencode` 里的高级 agent 到底各自适合干什么。
2. 日常应该怎么切换不同工作模式，而不是一把梭。
3. 配置文件到底放在哪、哪些字段最值得改、哪些改法容易把体验改坏。

---

## 1. 它到底在做什么

`oh-my-opencode` 本质上不是单个大模型提示词，而是一层 **多 agent 编排层**。

它会把一个请求拆成不同角色来协作：

- **Sisyphus** 负责任务总控、判断意图、分派子任务。
- **Prometheus** 负责先问清楚需求、先做计划。
- **Atlas** 负责把计划拆成执行任务并持续推进。
- **Oracle** 负责高质量只读咨询，常用于架构和难题判断。
- **Hephaestus** 负责深度编码和长程自主执行。
- **Explore / Librarian** 负责代码库搜索、外部文档搜索、资料补全。

也就是说，你表面上是在和一个 agent 对话，实际上它在背后会根据任务类型自动调度不同角色。

---

## 2. 高级 agent 用法：什么时候该用谁

### 2.1 Sisyphus：默认总控

Sisyphus 是默认主入口。

适合场景：

- 你不想手动指定路径，只想让它自己先理解问题。
- 你希望它自动调用搜索、子任务、校验、诊断。
- 你做的是“中等以上复杂度”的开发任务。

实际理解可以很简单：

- **普通开发默认先交给 Sisyphus**。
- 如果你懒得想流程，就直接让它进入 `ultrawork`。

注意点：

- 官方文档里明确说明，Sisyphus 原生更偏 Claude / Kimi / GLM 这类“强指令跟随、强编排风格”的模型。
- 但新版已经给 **GPT-5.4** 增加了专门 prompt 路径，所以在 OpenAI-only 环境里仍然能用，只是通常不如 Claude 系更“丝滑”。

---

### 2.2 Ultrawork：最省脑的工作模式

如果你只记一个高级用法，就记这个。

直接在请求里带上：

```text
ultrawork
```

或者简写：

```text
ulw
```

适合场景：

- 你要它“直接做完”。
- 你已经明确目标，不想逐步沟通。
- 你希望它自己探索代码、自己找资料、自己验证。

典型例子：

- `ultrawork，帮我把设置页改成双栏布局，并保证构建通过。`
- `ulw，排查这个 typescript 类型错误，修好后把原因讲清楚。`

这类模式下，它会更积极地：

- 并行搜索代码
- 拉外部文档
- 分派子 agent
- 做验证和回归检查

---

### 2.3 Prometheus：先计划、后执行

Prometheus 是规划模式。

它和 `ultrawork` 的差别不在于“聪明不聪明”，而在于 **先问问题，先消灭歧义**。

适合场景：

- 多天项目
- 重构
- 架构变更
- 需求还不够清楚
- 你想先看一版计划再开工

常见进入方式：

- 在界面里按 **Tab** 进入 planner 模式
- 或者用文档中提到的 `@plan "你的任务"`

Prometheus 的价值是：

- 它会先把模糊请求拆成明确任务。
- 它会主动发现“这里其实还缺一个决策”。
- 它更适合高风险任务，不容易一上来就做错方向。

---

### 2.4 Atlas：把计划真正推进下去

如果说 Prometheus 是“项目经理”，Atlas 更像“执行协调器”。

通常流程是：

1. 先让 Prometheus 产出计划。
2. 再运行：

```text
/start-work
```

然后 Atlas 会接管：

- 按任务推进
- 跟踪 todo
- 累积前面任务的发现
- 做分步验证

适合场景：

- 任务链比较长
- 希望跨多个子任务保持上下文
- 想把“计划 → 执行”这件事拆开管理

---

### 2.5 Oracle：难题、架构题、风险题

Oracle 是只读高质量顾问。

它不应该拿来做普通搜索，它更适合做“判断题”：

- 这个重构方向对不对？
- 这两种方案谁风险更低？
- 这里是不是有安全问题？
- 这个 bug 表象背后的根因可能是什么？

适合场景：

- 架构抉择
- 多系统边界
- 连续几次修复都失败
- 需要高质量审查结论

不适合场景：

- 查一个文件里某个函数在哪
- 看某个 npm API 用法
- 普通文档搜索

这些事情应该交给 Explore / Librarian，而不是 Oracle。

---

### 2.6 Hephaestus：深度编码专员

Hephaestus 是 GPT 风格最重的 agent 之一。

官方文档的核心观点很明确：

- Hephaestus 适合 **目标导向、长程自主、深度编码**。
- 它不是“问答型 agent”，更像“丢给他一个硬问题，他自己埋头做”。

适合场景：

- 多文件复杂改动
- 深度重构
- 难 bug
- 大范围自主探索

注意点：

- 官方文档把它和 **GPT-5.3 Codex** 强绑定。
- 如果你是 OpenAI-only 用户，`deep` 类任务和 Hephaestus 通常都值得保留给 Codex。
- 不建议把它改成 Claude 类模型，官方也明确提示这种替换容易退化。

---

### 2.7 Explore / Librarian：快搜索和外部补课

这两个 agent 很多人低估了，实际上它们很重要。

### Explore

偏本地代码库搜索：

- 哪个模块实现了某功能
- 相似模式在哪里
- 多文件结构怎么连起来

### Librarian

偏外部知识搜索：

- 官方文档
- GitHub 仓库说明
- 第三方库最佳实践
- 真实开源项目示例

经验上可以这么理解：

- **查自己项目** → Explore
- **查外部资料** → Librarian

---

### 2.8 Metis 和 Momus：计划审查与质量复核

这两个角色属于“高级玩法”里很容易被忽视的部分。

### Metis

偏“计划前的漏洞分析”。

它适合回答：

- 这个需求里是不是还漏掉了前提？
- 这个计划有没有假设过度？
- 这里是否还缺澄清问题？

### Momus

偏“严格审查”。

它适合回答：

- 这份计划够不够明确？
- 验收标准是否真的可验证？
- 当前结论有没有遗漏风险？

如果你要做比较严肃的工程任务，最好把这两个角色理解成：

- **Metis：补洞**
- **Momus：挑刺**

---

## 3. 一个实用的工作流

如果你不确定该怎么用，可以用下面这套默认流程。

### 3.1 小任务

直接说需求，必要时加 `ultrawork`：

```text
ultrawork，帮我把这个函数重命名并跑一下相关测试
```

### 3.2 中型功能

先让 Sisyphus 理解，再决定是否进入 Planner：

```text
我想给设置页增加模型切换能力，先看下当前结构，再给我一个实现方案
```

### 3.3 大任务 / 高风险任务

先规划，再执行：

1. Tab 进入 Prometheus 模式
2. 通过对话把需求澄清清楚
3. 让它出计划
4. 执行 `/start-work`

### 3.4 卡住的时候

优先这样分流：

- 本地结构不清楚 → 让它多用 Explore
- 库文档不清楚 → 让它多用 Librarian
- 方案不确定 → 咨询 Oracle
- 真正的大改造 → 走 Prometheus + Atlas

---

## 4. 常用命令与入口

以下是最常用、最值得记住的入口。

### 4.1 安装

```bash
bunx oh-my-opencode install
```

也支持非交互安装，例如：

```bash
bunx oh-my-opencode install --no-tui --claude=no --openai=yes --gemini=no --copilot=no
```

### 4.2 查看可用模型

```bash
opencode models
```

### 4.3 查看 provider 认证

```bash
opencode providers list
```

### 4.4 启动 OpenCode

```bash
opencode
```

### 4.5 医生模式排查配置

```bash
bunx oh-my-opencode doctor --verbose
```

这个命令非常有用，适合检查：

- 插件是否加载
- OpenCode 版本是否符合要求
- 某些工具或 MCP 是否缺失
- 当前配置文件是否有效

### 4.6 开始计划执行

```text
/start-work
```

---

## 5. 配置文件路径：到底放哪

官方配置参考文档给出的优先级是：

1. 项目级：`.opencode/oh-my-opencode.jsonc` 或 `.opencode/oh-my-opencode.json`
2. 用户级：
   - macOS / Linux：`~/.config/opencode/oh-my-opencode.jsonc`
   - Windows：`%APPDATA%\opencode\oh-my-opencode.jsonc`

也就是说：

- **项目级配置优先于用户级配置**。
- `.jsonc` 优先于 `.json`。

### 5.1 OpenCode 主配置

OpenCode 自己的主配置通常是：

- macOS / Linux：`~/.config/opencode/opencode.json`
- Windows：`%APPDATA%\opencode\opencode.json`

这里通常会放：

- provider 配置
- plugin 数组
- 模型定义
- OpenCode 自身 agent 配置

### 5.2 认证信息位置

认证信息通常不一定和 `opencode.json` 放在一起。

在本机实际环境里，我看到 OpenCode 的认证信息落在：

```text
C:\Users\Administrator\.local\share\opencode\auth.json
```

这类文件一般存 provider 的 OAuth / token 信息。

所以要区分两类文件：

- **配置文件**：控制模型、插件、agent 分工
- **认证文件**：控制你有没有登录某 provider

---

## 6. `oh-my-opencode.json` 最值得关注的字段

最重要的其实就四块：

- `agents`
- `categories`
- `background_task`
- `runtime_fallback`

### 6.1 agents

用于覆盖特定 agent 的模型。

示例：

```jsonc
{
  "agents": {
    "oracle": {
      "model": "openai/gpt-5.4-pro",
      "variant": "xhigh"
    },
    "explore": {
      "model": "openai/gpt-5.4",
      "variant": "medium"
    }
  }
}
```

### 6.2 categories

这是 `oh-my-opencode` 很核心的一层。

Sisyphus 派发任务时，很多时候不是直接选模型，而是先选 **category**。

内置常见类别：

- `visual-engineering`
- `ultrabrain`
- `deep`
- `artistry`
- `quick`
- `unspecified-low`
- `unspecified-high`
- `writing`

你真正要调体验，往往不是只改 `agents`，而是 **一起看 `categories`**。

### 6.3 background_task

用于控制并发。

示例：

```jsonc
{
  "background_task": {
    "providerConcurrency": {
      "openai": 3
    },
    "modelConcurrency": {
      "openai/gpt-5.4-pro": 2,
      "openai/gpt-5.3-codex": 2
    }
  }
}
```

如果你想让体验更快，这块比很多人想象中更重要。

### 6.4 runtime_fallback

是否开启运行时 fallback。

最简单的开法：

```json
{
  "runtime_fallback": true
}
```

如果某个模型出错，它会尝试自动退回备用链路。

---

## 7. OpenAI-only 用户怎么理解配置

如果你只有 OpenAI 模型，最实用的理解方式是：

- **最强判断位**：给 `oracle`、`momus`、`ultrabrain`
- **深工位**：给 `hephaestus`、`deep`
- **快响应位**：给 `explore`、`librarian`、`quick`、`writing`
- **主流程位**：给 `sisyphus`、`prometheus`、`metis`、`atlas`

一个典型的 OpenAI-only 思路是：

- `gpt-5.4-pro/xhigh` 留给最需要判断质量的点
- `gpt-5.4` 留给主流程和快任务
- `gpt-5.3-codex` 留给 Hephaestus / deep

### 7.1 为什么不建议乱改

根据官方 `agent-model-matching.md` 的说明：

- **Sisyphus** 原生更偏 Claude/Kimi/GLM 风格。
- **Hephaestus** 原生更偏 GPT/Codex 风格。
- **Explore / Librarian** 本来就是速度型工具人，不适合硬升到超重模型。

所以“模型越贵越强”不等于“每个 agent 都该用最贵的模型”。

最容易犯的错有三个：

1. 给 Explore / Librarian 上太重的模型，结果又慢又贵。
2. 把 Hephaestus 改成不适合的模型家族。
3. 只改 `agents` 不改 `categories`，结果派发链路和你想的不一致。

---

## 8. 一个适合高级用户的配置思路

这里不给绝对模板，而给判断逻辑。

### 8.1 想要“最稳”

- 保留官方默认的角色分工逻辑
- 只对少数 agent 做 override
- 开启 `runtime_fallback`
- 用 `doctor --verbose` 持续检查

### 8.2 想要“更快”

- 把 `explore` / `librarian` / `quick` 放到更快模型
- 主流程位使用中高强度模型
- 核心判断位仍保留最强模型
- 适当控制 `background_task` 并发

### 8.3 想要“更强判断”

- 优先升级 `oracle`
- 其次升级 `momus`
- 再考虑 `ultrabrain`

通常不要第一时间去猛改 `sisyphus`。

---

## 9. 常见坑

### 9.1 配置文件路径写对了，但其实没生效

常见原因：

- 项目级 `.opencode/oh-my-opencode.jsonc` 把用户级覆盖了
- 你改的是 `.json`，但 `.jsonc` 同目录存在且优先级更高

### 9.2 你以为是配置问题，其实是 provider 没认证

先检查：

```bash
opencode providers list
```

如果 provider 没登录，模型名写得再漂亮也没用。

### 9.3 你改了 agent，但 category 没改

很多任务最终是按 category 派发的。

这意味着：

- 你只改 `agents.explore`，不代表所有轻任务都会走它。
- 你只改 `hephaestus`，不代表 `deep` 类派发也自动同步。

### 9.4 用错角色

- 资料搜索用 Oracle：太浪费
- 快 grep 用超强模型：太慢
- 大规划不走 Prometheus：容易中途返工

---

## 10. 推荐的阅读顺序

如果你后面还要继续深入，建议按下面顺序看官方资料：

1. `docs/guide/overview.md`
2. `docs/guide/installation.md`
3. `docs/reference/configuration.md`
4. `docs/guide/agent-model-matching.md`

对应你最该建立的理解是：

- 先理解工作模式
- 再理解安装和 provider
- 再理解配置文件结构
- 最后理解“为什么某 agent 更适合某类模型”

---

## 11. 本机路径示例（当前环境）

以下是当前机器里实际出现过的路径，方便你以后排查：

```text
OpenCode 主配置：
C:\Users\Administrator\.config\opencode\opencode.json

Oh My OpenCode 配置：
C:\Users\Administrator\.config\opencode\oh-my-opencode.json

OpenCode 认证信息：
C:\Users\Administrator\.local\share\opencode\auth.json
```

如果你机器上的 `%APPDATA%\opencode\` 与 `C:\Users\Administrator\.config\opencode\` 同时存在，建议以 **当前实际被 OpenCode 读取到的那一份** 为准，不要只看路径习惯。

---

## 12. 一句话结论

如果你只是想把 `oh-my-opencode` 用顺手，最值得记住的是：

- 默认入口是 **Sisyphus**。
- 懒人模式直接 `ultrawork`。
- 大任务先走 **Prometheus → /start-work → Atlas**。
- 难判断问题交给 **Oracle**。
- 深度编码问题交给 **Hephaestus**。
- 本地搜代码用 **Explore**，外部找资料用 **Librarian**。
- 改配置时，**同时看 `agents` 和 `categories`**，别只改一边。
