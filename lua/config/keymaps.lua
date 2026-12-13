-- lua/config/keymaps.lua
-- 本文件定义全局通用快捷键，不依赖任何第三方插件。
--
-- vim.keymap.set(mode, lhs, rhs, opts) 的几个要点：
--   mode  模式名，可以是字符串或字符串数组。常用："n" 普通、"i" 插入、
--         "x" 可视(Visual)、"s" 选择(Select)、"v" = x + s、"t" 终端。
--   opts  常用字段：desc 描述（会显示在 :map 和 which-key 里）、
--         silent 不在命令行回显、expr 把 rhs 当表达式求值。
--   注意：vim.keymap.set 默认就是 noremap = true（不递归），不用手写。
--
-- 保持克制：Neovim 自带一批默认映射（:help default-mappings），
-- 想要的行为如果内置已经有了，就不要再映射一遍。清单见 docs/cheatsheet.md。

local map = vim.keymap.set

-- 小工具：统一补上 silent = true，只需要传一句描述。
-- 这样每行映射不用重复写 { desc = "...", silent = true }。
local function opts(desc)
  return { desc = desc, silent = true }
end

-- ====================================================================
-- 1. 窗口尺寸调整
-- ====================================================================
-- 用 Ctrl + 方向键调整分屏大小。
-- 选 Ctrl 而不是 Alt，是因为 Alt 在终端里的传递最不可靠：
-- macOS 上 Option 默认被当作输入特殊字符的组合键而不是 Alt，
-- 部分 Linux 终端也会把 Alt 组合吃掉。Ctrl + 方向键则各终端表现一致。
map("n", "<C-Up>", "<cmd>resize +2<CR>", opts("增加窗口高度"))
map("n", "<C-Down>", "<cmd>resize -2<CR>", opts("减少窗口高度"))
map("n", "<C-Left>", "<cmd>vertical resize -2<CR>", opts("减少窗口宽度"))
map("n", "<C-Right>", "<cmd>vertical resize +2<CR>", opts("增加窗口宽度"))

-- ====================================================================
-- 2. 可视模式增强
-- ====================================================================
-- 下面全部用 "x"（纯 Visual 模式）。
-- 不能用 "v"，因为 "v" 等于 Visual + Select 两种模式；
-- Select 模式下按任意可打印字符应当是「替换选中内容」，
-- 把 J/K/</> 映射进去，以后用代码片段(snippet)跳转占位符时就会出怪事。
-- 规则：处理选区行为的映射一律用 "x"。

-- 整块上下移动选中的行
--   :m '>+1  把选区移动到「选区最后一行的下一行」之后
--   gv       重新选中刚才那块（:m 之后选区会丢失）
--   =        对选区重新做一次自动缩进
map("x", "J", ":m '>+1<CR>gv=gv", opts("向下移动选中的行"))
map("x", "K", ":m '<-2<CR>gv=gv", opts("向上移动选中的行"))

-- 连续缩进：缩进后自动重新选中，可以连着按 < 或 >
map("x", "<", "<gv", opts("向左缩进并保持选中"))
map("x", ">", ">gv", opts("向右缩进并保持选中"))

-- ====================================================================
-- 3. 系统剪贴板
-- ====================================================================
-- options.lua 里刻意没设 clipboard 选项，y/d/p 只走 Vim 自己的寄存器，
-- 和系统剪贴板互不干扰。需要跨程序传内容时才走这组 <leader> 映射，
-- 相当于把 "+ 前缀提前按好了。
--
-- 记法：和原生的 y / yy / p / P 完全对应，只是前面多按一个 <leader>。
--   <leader>y{motion}  复制一个范围，如 <leader>yiw 复制光标下的词、<leader>yap 复制整段
--   <leader>yy         复制当前行
--   <leader>y          在可视模式下 = 复制选中区域
-- <leader>y 既是完整映射、又是 <leader>yy 的前缀，这是 Vim 里 y / yy 一样的结构：
-- 下一个键不是 y 就立刻当作动作处理，不会互相干扰。
map({ "n", "x" }, "<leader>y", '"+y', opts("复制到系统剪贴板"))
map("n", "<leader>yy", '"+yy', opts("复制当前行到系统剪贴板"))

-- 这里不写成 '"+Y'：映射默认不递归，'"+Y' 会落到内建的 Y（整行），
-- 而不是 Neovim 默认映射里的 Y（= y$，复制到行尾）。直接写 y$ 意图更清楚。
map("n", "<leader>Y", '"+y$', opts("复制到行尾（系统剪贴板）"))

-- 粘贴系统剪贴板的内容。可视模式下用它替换选区是安全的：
-- 被替换掉的内容进的是无名寄存器，不会把 + 里的内容冲掉，可以连续粘贴多次。
map({ "n", "x" }, "<leader>p", '"+p', opts("粘贴系统剪贴板"))
map({ "n", "x" }, "<leader>P", '"+P', opts("粘贴系统剪贴板到光标前"))

-- 后端由 options.lua 第 5 节和 Neovim 的自动探测决定，用 :checkhealth vim.provider 排查。

-- ====================================================================
-- 4. 内嵌提示开关
-- ====================================================================
-- 内嵌提示（inlay hints）默认开着，在 options.lua 第 9 节打开。
-- 这里给一个临时开关：读一段陌生代码时它很有用，但要数对齐、要截图、
-- 或者提示比代码本身还长的时候，按一下先关掉。
--
-- 不传第二个参数就是全局开关，和 options.lua 里那次调用作用范围一致。
-- 只想关当前这个文件的话把参数写全：
--   vim.lsp.inlay_hint.enable(false, { bufnr = 0 })
map("n", "<leader>ch", function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, opts("开关内嵌提示"))

-- ====================================================================
-- 5. 插入模式下跳到行首 / 行尾
-- ====================================================================
-- Emacs 风格，shell 和大多数输入框里也是这两个键；Vim 配置里是同一组映射。
-- 代价：覆盖了内置的 i_CTRL-A（再插入一次上次输入的内容）
-- 和 i_CTRL-E（插入下一行同一列的字符），这两个日常几乎用不到。
--   <C-o>^  临时回到普通模式执行一次 ^（行首第一个非空字符），然后回到插入模式
--   <End>   直接移到行尾
-- 两者都不会结束这次插入，所以 . 重复和 u 撤销仍然把整次输入算作一个动作。
--
-- <C-e> 和补全菜单不冲突：blink.cmp 的 default 预设把它定义成
-- { "hide", "fallback" }（lua/plugins/cmp.lua），菜单开着时只关菜单，
-- 菜单没开时交还给这里的映射。
map("i", "<C-a>", "<C-o>^", opts("跳到行首"))
map("i", "<C-e>", "<End>", opts("跳到行尾"))

-- ====================================================================
-- 6. 工作区模板
-- ====================================================================
-- 「工作区模板」= 一个项目里经常要一起打开的那几个文件。项目在自己的
-- .nvim.lua 里只声明数据（名字 → glob 列表），这里负责打开：
--
--   vim.g.workspace_templates = {
--     ["production inventory"] = { "inventory/production/*.yml" },
--   }
--
-- 按 <leader>qw：只有一个模板就直接打开，多个就用 vim.ui.select 选
-- （界面由 fzf-lua 接管，见 lua/plugins/fzf.lua）。
--
-- 分工：逻辑写在这里而不是各项目的 .nvim.lua 里，是为了项目文件只剩
-- 一张表 —— 改起来不用读代码，:trust 时一眼看得完。
-- 和会话的关系：模板负责「第一次把文件开起来」，打开文件会让 persisted
-- 开始记录（lua/plugins/persisted.lua），之后的工作现场由会话负责。
--
-- 几个决定：
--   * 相对路径以「从 cwd 往上最近的、有 .nvim.lua 的目录」为准，也就是
--     声明模板的那个项目根，所以在子目录里启动 nvim 也能找到文件。
--     找不到 .nvim.lua 时退回 cwd。
--   * 用 globpath 而不是 glob(root .. pattern)：根目录本身的路径里如果
--     有 [ ] * 这类字符，不会被误当成通配符。
--   * 只作为缓冲区打开（barbar 标签），不分屏：:badd 把每个文件加进
--     缓冲区列表（不读文件），再 :edit 第一个。
--   * 不用 :args：它会先填参数列表、再读文件，而读文件正是 persisted
--     懒加载的时机；persisted 加载时看到 argc() > 0，就当成「带文件名
--     启动」而不记录会话，退出时这几个文件不会存进目录会话。
--   * 已经打开、改了没存的缓冲区不受影响：hidden 默认开着，:edit 不会
--     因为当前缓冲区有改动而报错。
local function open_workspace_template(name, patterns)
  local root = vim.fs.root(vim.fn.getcwd(), ".nvim.lua") or vim.fn.getcwd()

  local files, seen = {}, {}
  for _, pattern in ipairs(patterns) do
    for _, path in ipairs(vim.fn.globpath(root, pattern, false, true)) do
      if vim.fn.isdirectory(path) == 0 and not seen[path] then
        seen[path] = true
        table.insert(files, path)
      end
    end
  end

  if #files == 0 then
    vim.notify(
      ("工作区模板「%s」没有匹配到文件（根目录 %s）"):format(name, root),
      vim.log.levels.WARN
    )
    return
  end

  for _, path in ipairs(files) do
    vim.cmd("badd " .. vim.fn.fnameescape(path))
  end
  vim.cmd("edit " .. vim.fn.fnameescape(files[1]))
end

map("n", "<leader>qw", function()
  local templates = vim.g.workspace_templates
  if type(templates) ~= "table" or vim.tbl_isempty(templates) then
    vim.notify("当前项目没有声明工作区模板（vim.g.workspace_templates）", vim.log.levels.INFO)
    return
  end

  local names = vim.tbl_keys(templates)
  table.sort(names)
  if #names == 1 then
    open_workspace_template(names[1], templates[names[1]])
    return
  end

  vim.ui.select(names, { prompt = "工作区模板" }, function(choice)
    if choice then
      open_workspace_template(choice, templates[choice])
    end
  end)
end, opts("打开工作区模板"))
