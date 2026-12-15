# BMAD · 项目环境还原

在仓库根目录运行以下命令。需要 uv 和 Python 3.11 或更高版本。

```sh
uv run --no-cache scripts/restore_bmad.py
uv run --no-cache scripts/restore_bmad.py --check
```

脚本从 [npm 官方包](https://registry.npmjs.org/bmad-method/-/bmad-method-6.12.0.tgz)读取 BMAD Method 6.12.0，对应[上游提交](https://github.com/bmad-code-org/BMAD-METHOD/tree/05bfbd46d00766ec88eb9b42e76be2c575d64d7b)。脚本先校验锁定的 SHA-512 和 [MIT 许可](LICENSE)，然后按清单写入文件。离线时加 `--archive /path/to/bmad-method-6.12.0.tgz`。不会执行 npm 安装器或下载包中的代码。

- 版本库保留项目政策、工作流选择、共享 TOML、模块和技能目录、正式规格、验收和调研记录。
- 还原 29 个技能到 Codex 和 Claude Code 的项目技能目录，同时生成 OpenCode 命令、共享脚本及模块帮助文件。Codex 技能均要求显式调用。还原后在项目中新开会话。
- 初次还原会创建本地配置。个人称呼、沟通语言及旧技能使用的 YAML 留在本机。默认称呼 Reader，中文沟通。团队改动放入 `_bmad/custom/config.toml`，个人覆盖放入 `_bmad/custom/config.user.toml`。旧技能读取本地 core 和 bmm 目录的 config.yaml。
- 遇到已修改的运行文件会停止，先审查差异。原安装器的 files-manifest.csv 含个人配置摘要，不作为还原输入。升级版本时一起核对摘要、许可、清单、忽略路径和干净目录的还原结果。

## 验证

```sh
uv run --no-cache _bmad/scripts/resolve_config.py --project-root "$PWD" --key core
uv run --no-cache _bmad/scripts/render_skill.py --project-root "$PWD" --skill "$PWD/.agents/skills/bmad-build-auto"
```

第二条命令只生成工作流快照。项目入口见 [AGENTS.md](../AGENTS.md)，验收范围见 [NoteP 触控与日常连接规格](../_bmad-output/specs/spec-notep-touch-daily/SPEC.md)。
