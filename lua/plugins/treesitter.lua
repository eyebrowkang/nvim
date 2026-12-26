-- lua/plugins/treesitter.lua
-- 语法解析器：nvim-treesitter
--
-- treesitter 把源码解析成一棵语法树，Neovim 用这棵树来做语法高亮、
-- 判断「光标现在在哪个函数里」等等。它比传统的正则高亮准得多：
-- 传统方式是按字符模式猜，treesitter 是真的按语言文法解析。
--
-- Neovim 0.12 自带解析引擎，但只随包发了 7 个解析器
-- （c · lua · markdown · markdown_inline · query · vim · vimdoc），
-- 这个插件负责下载和编译其余语言的解析器。
--
-- ⚠ 需要两个外部工具，两个平台都要装：
--     C 编译器      macOS: xcode-select --install
--                   Linux: apt install build-essential
--     tree-sitter   要求 0.26.1 以上
--                   macOS: brew install tree-sitter
--                   Linux: 从 github.com/tree-sitter/tree-sitter 的 release 下二进制
--                          （apt 源里的版本通常太旧）
--   注意 CLI 不要用 npm 装，插件官方明确要求用包管理器装的版本。
--   缺任何一个，装解析器会失败，但不影响其他插件，也不影响已装好的解析器。
--   自查：:checkhealth nvim-treesitter

return {
  {
    "nvim-treesitter/nvim-treesitter",

    -- 必须指明 main。这个仓库有两条并存的分支，而且是「完全不兼容的重写」：
    --   main    当前版本，要求 Neovim 0.12+。就是这里用的。
    --   master  旧版本，已冻结，只为 Neovim 0.11 及更早保留。
    -- 网上大量教程写的还是 master 那套 API
    -- （setup { ensure_installed = ..., highlight = { enable = true } }），
    -- 在 main 上完全不存在，照抄会静默无效。判断办法见下面 config 里的写法。
    branch = "main",

    -- 插件官方文档明确写了「不支持懒加载」，所以不能给它加 event / cmd。
    lazy = false,

    -- 插件更新后用下方的串行命令更新版本不匹配的解析器。
    -- 解析器的版本必须和插件里记录的版本对得上：查询文件是指向插件目录的软链接，
    -- 插件一更新就变新，解析器却要重新编译。两者错开时，查询会报
    -- "Query error ... Impossible pattern"，vim 解析器过期时一按 : 就报错。
    -- 带 ! 表示等编译完成。代价是这段时间 Neovim 不响应按键；不等的话，
    -- 更新完插件就退出会中断编译，把错开的状态留到下次启动。
    build = ":TSUpdate!",

    config = function()
      local ts = require("nvim-treesitter")
      -- 默认最多并发 100 个任务。串行编译耗时更长，但能降低小内存机器的峰值内存。
      local max_jobs = 1
      -- :TSUpdate! 每个阶段最多等 10 分钟，避免下载卡住时永远不返回。
      local wait_ms = 10 * 60 * 1000

      -- 每次启动异步补装缺失的解析器，改完列表后重启即可。
      -- 已经装过的会被跳过，不会重复编译。
      -- 完整可选列表见插件仓库的 SUPPORTED_LANGUAGES.md，或用 :TSInstall <Tab> 补全。
      local installation = ts.install({
        -- 配置和脚本
        "bash",
        "lua",
        "luadoc",
        "vim",
        "vimdoc",
        "query",

        -- 标记与数据格式
        -- 没有 jsonc：带注释的 json 用的就是 json 解析器（可以自己验证：
        -- :lua =vim.treesitter.language.get_lang("jsonc") 会打印 json）。
        -- 写上去的话启动补装时会警告 "skipping unsupported language"。
        "markdown",
        "markdown_inline",
        "json",
        "yaml",
        "toml",

        -- 网页
        "html",
        "css",
        "javascript",
        "typescript",
        "tsx",

        -- 基础设施即代码
        -- terraform 解析器是 hcl 的一个方言，依赖 hcl；两个都写上意思更清楚，
        -- 而且 .terraform.lock.hcl 这类纯 HCL 文件用的就是 hcl。
        -- .tfvars（文件类型 terraform-vars）nvim-treesitter 已经映射到 terraform。
        "hcl",
        "terraform",

        -- 其他常用
        "c",
        "python",
        "regex",
        "diff",

        -- git 相关文件
        "git_config",
        "gitcommit",
        "gitignore",
      }, { max_jobs = max_jobs })

      -- 原生 :TSUpdate 不传并发上限。保留按语言更新、补全和结果提示，
      -- 让手动更新和 lazy.nvim 的构建钩子都等补装结束，避免两批编译重叠。
      --   :TSUpdate   后台更新，不影响继续编辑
      --   :TSUpdate!  等更新完成才返回，失败时报错；给上面的 build 用，
      --               lazy.nvim 据此把构建标记为失败，不会悄悄留下旧解析器
      vim.api.nvim_create_user_command("TSUpdate", function(args)
        local function update()
          return ts.update(args.fargs, { max_jobs = max_jobs, summary = true })
        end

        if not args.bang then
          installation:await(update)
          return
        end

        -- 全新安装时没有旧解析器，不存在版本错开，留给上面的补装在后台完成，
        -- 否则首次启动要卡到所有解析器编译完。
        if #ts.get_installed() == 0 then
          return
        end

        -- pwait 不抛错：补装失败不该挡住已有解析器的更新，原因可用 :TSLog 查看。
        installation:pwait(wait_ms)
        local ok, updated = update():pwait(wait_ms)
        if not (ok and updated) then
          error("解析器更新失败，原因见 :TSLog；解决后执行 :TSUpdate!", 0)
        end

        -- 已载入的旧解析器无法在当前进程里替换，查询却已经是新的，重启前仍会报错。
        -- lazy.nvim 会收走构建命令的输出，延后一步才能显示在屏幕上。
        vim.schedule(function()
          vim.notify(
            "解析器已和插件同步；若有更新，请重启 Neovim，重启前按 : 可能报错",
            vim.log.levels.WARN
          )
        end)
      end, {
        nargs = "*",
        bang = true,
        bar = true,
        complete = function(prefix)
          return vim.tbl_filter(function(lang)
            return vim.startswith(lang, prefix)
          end, ts.get_installed())
        end,
        desc = "串行更新已安装的语法解析器",
      })

      -- 装了解析器 ≠ 高亮就开了，这两件事在 main 分支上是分开的。
      --
      -- Neovim 0.12 只在四个内置的 ftplugin 文件里主动调用 vim.treesitter.start()
      -- （lua / markdown / query / help），除此之外没有任何通用机制。
      -- 也就是说上面装的 python、yaml 等等，不写这段就一直用老的正则高亮。
      -- 确认办法：打开一个 .py 文件，把光标停在有颜色的字上执行 :Inspect，
      -- 列出的高亮组里有 @ 开头的（@function.python 之类）就是 treesitter 在管。
      vim.api.nvim_create_autocmd("FileType", {
        desc = "为装了解析器的文件类型开启 treesitter 高亮",
        callback = function(args)
          local ft = vim.bo[args.buf].filetype

          -- Jinja 模板要跳过。lua/config/filetype.lua 把 nginx.conf.j2 这类文件
          -- 识别成 `nginx.jinja` 这样的复合类型，而下面的 get_lang 只看点号前面
          -- 那一半 —— 结果是拿底层语言的解析器去解析一个满是 {{ }} / {% %} 的
          -- 模板，整篇都是错误节点，还会顶掉自带的 syntax/jinja.vim 那层高亮。
          -- 这类文件用正则语法就够了，treesitter 这边直接不接手。
          if ft:find("%.jinja$") then
            return
          end

          -- 文件类型名和解析器名不总是一样（比如 ft=sh 对应解析器 bash），
          -- get_lang 负责这层翻译；没有对应关系时它原样返回文件类型名。
          -- 带点号的复合类型它会自己拆开取前半段，所以 yaml.ansible 得到的是 yaml。
          local lang = vim.treesitter.language.get_lang(ft)

          -- language.add 会去 runtimepath 里找这个解析器：
          -- 找到并加载成功返回 true，找不到返回 nil（不会报错，可以直接当条件用）。
          -- 有了这层判断，没装解析器的语言就静静地退回原来的高亮，不会满屏报错。
          if lang and vim.treesitter.language.add(lang) then
            vim.treesitter.start(args.buf, lang)
          end
        end,
      })

      -- 折叠不在这里配。foldexpr 是全局选项，和这个插件没有依赖关系 ——
      -- lua/config/options.lua 第 10 节把它设成了 vim.treesitter.foldexpr()。
      -- 上面这段 autocmd 让解析器挂上，折叠自然就有了；没装解析器的文件不折叠也不报错。
      --
      -- 这里没开 treesitter 缩进：插件文档自己标注为 experimental，不适合当默认。
    end,
  },
}
