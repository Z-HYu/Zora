import { currentLocale } from "./scope";

type Language = ReturnType<typeof currentLocale>;

function label(zh: string, en: string) {
  return (language: Language) => language === "en" ? en : zh;
}

const messages = {
  // Host commands
  "host.invalidCommand": label("命令格式无效", "Invalid command format"),
  "host.threadBusy": label("本会话已有任务正在执行，请等待任务结束。", "A task is already running in this chat. Wait for it to finish."),
  "host.threadDeleted": label("会话已删除，请在新会话中发送。", "This chat was deleted. Send your message in a new chat."),
  "host.duplicateRun": label("任务 ID 已存在", "A run with this ID already exists."),
  "host.notAuthenticated": label("请先连接并验证设备。", "Connect and authenticate this device first."),
  "host.localAdmin": label("请在本机桌面端执行此操作。", "Perform this action on the local desktop."),
  "host.remote": label("请通过配对设备提交任务。", "Submit the task through a paired device."),
  "host.pairInput": label("请提供配对码和客户端 ID。", "A pairing code and client ID are required."),
  "host.pairRequired": label("请先配对此设备。", "Pair this device first."),
  "host.target": label("目标设备不匹配。", "The destination device does not match."),
  "host.expired": label("远程指令已过期。", "The remote command expired."),
  "host.verify": label("无法验证远程指令，请检查设备配对。", "Unable to verify the remote command. Check device pairing."),
  "host.unsupported": label("此设备不支持该远程指令。", "This device does not support that remote command."),
  "replay.version": (l: Language, version: string) => l === "en" ? `Unsupported replay_version: ${version}` : `不支持的回放版本：${version}`,
  "replay.range": label("回放结束序号必须大于或等于起始序号，或表示空历史。", "through_seq must cover from_seq or describe an empty history"),
  "replay.runMissing": (l: Language, id: string) => l === "en" ? `Run not found: ${id}` : `找不到任务：${id}`,
  "replay.invalidEnd": (l: Language, end: number, latest: number) => l === "en"
    ? `Invalid through_seq (${end}) for high_watermark (${latest})` : `回放结束序号 ${end} 无效，当前最新序号为 ${latest}`,
  "replay.ahead": (l: Language, start: number, latest: number) => l === "en"
    ? `from_seq (${start}) is ahead of high_watermark (${latest})` : `回放起始序号 ${start} 超过最新序号 ${latest}`,
  "replay.gap": (l: Language, seq: number) => l === "en" ? `History gap before seq ${seq}` : `序号 ${seq} 之前的历史记录不完整`,
  "replay.missing": (l: Language, expected: number, actual: number) => l === "en"
    ? `Missing sequence ${expected} before ${actual}` : `序号 ${actual} 之前缺少事件 ${expected}`,
  "replay.decode": (l: Language, seq: number) => l === "en" ? `Cannot decode event_log sequence ${seq}` : `无法解析序号为 ${seq} 的事件`,
  "host.approvalRun": (language: Language, id: string) => language === "en" ? `No active run found for approval_id: ${id}` : `未找到审批 ${id} 对应的进行中任务`,
  "host.approvalTool": (language: Language, id: string) => language === "en" ? `No pending tool call for approval ${id}` : `审批 ${id} 没有待执行的工具调用`,
  "host.denied": label("用户拒绝了执行请求。", "User denied execution permission."),
  "host.cannotPause": (language: Language, status: string) => language === "en" ? `Cannot pause a run in state ${status}` : `无法暂停状态为 ${status} 的任务`,
  "host.toolRunning": label("工具执行期间无法暂停", "Cannot pause while a tool is running"),
  "host.failure": label("命令处理失败", "Command processing failed"),
  "host.outcome": label("无法确认命令执行结果", "Could not verify command outcome"),
  "host.desktopSkills": label("请通过桌面应用管理技能", "Manage skills from the desktop app."),
  "host.newChat": label("新对话", "New chat"),
  "host.threadTitle": label("会话 ID 或标题无效", "Invalid thread_id or title"),
  "host.threadExists": label("会话已存在", "Thread already exists"),
  "host.threadId": label("会话 ID 无效", "Invalid thread_id"),
  "host.threadMissing": label("找不到会话", "Thread not found"),
  "host.titleRequired": label("请输入标题", "Title is required"),
  "host.cursorLimit": label("分页位置或数量无效", "Invalid before_id or limit"),
  "host.cursor": label("分页位置无效", "Invalid before_id"),
  "host.desktopManagement": label("请在本机桌面端使用 Zora 自管理", "Use Zora Self-Management on the local desktop."),
  "host.runId": label("任务 ID 无效", "Invalid run_id"),
  "host.runMissing": label("找不到任务", "Run not found"),
  "host.runEnded": label("任务已结束", "Run has ended"),
  "host.modelId": label("模型 ID 无效", "Invalid model_id"),
  "host.idRequired": label("请提供 ID", "id required"),
  "host.approvalInvalid": label("审批请求无效", "Invalid approval request"),
  "host.approvalMissing": label("找不到匹配的待审批请求", "No matching pending approval"),
  "host.desktopApproval": label("请在本机桌面端审批历史清理", "Approve history cleanup on the local desktop."),
  "host.fieldInvalid": (language: Language, field: string) => language === "en" ? `${field} is invalid` : `${field} 无效`,
  "host.modelMissing": (language: Language, id: string) => language === "en" ? `Model ${id} was not found` : `找不到模型 ${id}`,
  "host.cannotResume": (language: Language, status: string) => language === "en" ? `Cannot resume a run in state ${status}` : `无法恢复状态为 ${status} 的任务`,

  // Routing and execution
  "agent.empty": label("（模型未返回文本）", "(The model returned no text.)"),
  "agent.uploadedImage": label("请查看我上传的图片。", "Please review the image I uploaded."),
  "agent.imageRequest": label("[图片生成请求]", "[Image generation request]"),
  "agent.skillInvalid": label("技能已停用或文件校验失败", "The skill was disabled or its files could not be verified."),
  "agent.managementOff": label("本条消息未启用 Zora 自管理。请在技能页启用后手动选择，或打开自动匹配。", "Zora Self-Management is unavailable for this message. Enable it under Skills, then select it or turn on automatic matching."),
  "agent.paused": label("运行已暂停，尚未执行操作。", "Execution is paused. No action was taken."),
  "agent.unrecognized": label("模型未能可靠识别请求。请补充操作目标或重试。尚未执行操作。", "The model could not determine what you wanted. Specify the target or try again. No action was taken."),
  "agent.routeInvalid": label("路由解析失败，未执行操作", "The model's routing response was invalid. No action was taken."),
  "agent.scope": label("请补充具体的操作目标和范围。尚未执行操作。", "Please specify the target and scope. No action was taken."),
  "agent.unavailable": label("当前无法使用该技能，请检查技能设置或手动选择。", "This skill is unavailable. Check its settings or select a skill manually."),
  "agent.desktopOnly": label("请在本机桌面端启用并选择 Zora 自管理，单独发送一条文字指令。", "Enable and select Zora Self-Management on the local desktop, then send a single text request."),
  "agent.skillChanged": label("匹配的技能已停用或发生变化，请重新选择。", "The selected skill was disabled or changed. Select it again."),
  "agent.manual": label("手动选择", "Selected manually"),
  "agent.matched": label("模型语义匹配", "Matched by the model"),
  "agent.command": label("显式命令", "Explicit command"),
  "agent.skillLong": label("技能正文过长，请精简后重试", "The skill instructions are too long. Shorten them and try again."),
  "agent.skillStale": label("技能已变化，请重试", "The skill changed. Try again."),
  "agent.skillCancelled": label("技能已停用，已发生的操作不会自动撤销", "The skill was disabled. Actions already taken will not be undone automatically."),
  "agent.skillLoad": label("技能加载失败，请检查文件并重新导入", "The skill could not be loaded. Check its files and import it again."),
  "tool.running": label("正在执行", "Running"),
  "tool.completed": label("已完成", "Completed"),
  "tool.denied": label("已拒绝", "Denied"),
  "tool.failed": label("执行失败", "Failed"),
  "tool.cancelled": label("已停止", "Stopped"),

  // History management
  "history.help": label("Zora 自管理按最后更新时间统计或清理已结束及重启前中断的对话。可用 /status 查看状态，用 /history preview 1 month 统计，或用 /history delete 1 month 申请清理。永久删除前需要在本机桌面确认。", "Zora Self-Management counts or clears completed conversations and those interrupted by a restart, based on their last update. Use /status to check status, /history preview 1 month to count conversations, or /history delete 1 month to request deletion. Permanent deletion requires confirmation on the local desktop."),
  "history.scope": label("请明确是统计还是清理，以及时间范围。目前只能按最后更新时间筛选，无法按内容筛选。尚未执行操作。", "Specify whether to count or delete conversations and give a time range. Filters apply only to the last update time. No action was taken."),
  "history.expired": label("Agent 已重启，请重新预览并确认清理范围。", "The agent restarted. Preview and confirm the scope again."),
  "history.requiresLocal": label("需要本机自管理技能发起的有效请求", "A valid request from the local self-management skill is required."),
  "history.unapproved": label("未批准清理", "Deletion was not approved."),
  "history.desktop": label("请在运行 Zora 的本机桌面端管理历史对话。", "Manage conversations on the desktop where Zora is running."),
  "history.cancelled": label("已取消清理，没有删除任何对话。", "Cleanup cancelled. No conversations were deleted."),
  "history.failed": label("自管理操作未完成，请检查权限与技能状态。", "Self-management could not finish. Check permissions and whether the skill is enabled."),
  "history.range": label("请明确要保留的时间范围，例如“统计 30 天前的历史对话”或“清理 1 个月前的历史对话”。清理前会先请求确认。", "Specify a time range, such as “Count conversations older than 30 days” or “Delete conversations older than one month”. You will be asked to confirm before deletion."),
  "history.name": label("Zora 自管理", "Zora Self-Management"),
  "history.description": label("查看 Zora 运行状态，按最后更新时间统计和清理本机历史对话。清理前须审批，不影响长期记忆和用户文件。", "Check Zora’s status and count or clear local conversations by last update time. Cleanup requires approval and preserves long-term memory and user files."),
  "organizer.name": label("文件整理", "File Organizer"),
  "organizer.description": label("根据粘贴的文件清单生成分类建议，不访问或移动文件。", "Suggest categories for a pasted list of files without accessing or moving them."),
  "history.pending": (l: Language, n: number) => l === "en" ? `${n} awaiting approval` : `${n} 条待审批`,
  "history.active": (l: Language, n: number) => l === "en" ? `${n} still active` : `${n} 条尚未结束`,
  "history.retained": (l: Language, groups: string[]) => l === "en"
    ? `Protected conversations kept (${groups.join(", ")}). ` : `已保留受保护的对话（${groups.join("，")}）。`,
  "history.deleted": (l: Language, count: number, skipped: number, retained: string) => l === "en"
    ? `Permanently deleted ${count} conversation${count === 1 ? "" : "s"}. ` +
      (skipped ? `Skipped ${skipped} that changed or no longer exist. ` : "") +
      retained + "Long-term memory, audit records and user files were kept."
    : `已永久删除 ${count} 条历史对话。` + (skipped ? `另有 ${skipped} 条已变化或不存在，已跳过。` : "") +
      retained + "长期记忆、审计记录和用户文件已保留。",
  "history.status": (l: Language, total: number, pending: number, enabled: number, skills: number) => l === "en"
    ? `Zora is running locally. Conversations including this one: ${total}. Pending approvals: ${pending}. Enabled skills: ${enabled}/${skills}.`
    : `Zora 正在本机运行。共有 ${total} 条对话（含当前对话），${pending} 项待审批操作，已启用 ${enabled}/${skills} 个技能。`,
  "history.before": (l: Language, date: string) => l === "en"
    ? `last updated before ${date}` : `最后更新早于 ${date} 的历史对话`,
  "history.breakdown": (l: Language, finished: number, interrupted: number) => l === "en"
    ? ` (${finished} finished, ${interrupted} interrupted before restart)` : `（已结束 ${finished} 条，重启前中断 ${interrupted} 条）`,
  "history.preview": (l: Language, scope: string, count: number, breakdown: string, retained: string) => l === "en"
    ? `Eligible conversations ${scope}: ${count}${breakdown}. ${retained}Preview only. No conversations were deleted.`
    : `${scope}可清理 ${count} 条${breakdown}。${retained}此步仅预览，未删除任何对话。`,
  "history.none": (l: Language, scope: string, retained: string) => l === "en"
    ? `No eligible conversations were ${scope}. ${retained}`.trim() : `${scope}中没有可清理的记录，无需清理。${retained}`,
  "history.confirm": (l: Language, count: number, scope: string, breakdown: string) => l === "en"
    ? `Permanently delete ${count} conversation${count === 1 ? "" : "s"} ${scope}${breakdown}? ` +
      "Only the last update time is checked. Titles and content are ignored. The current conversation, active tasks and tasks awaiting approval are excluded. This cannot be undone."
    : `永久删除 ${count} 条${scope}${breakdown}？仅按最后更新时间筛选，不区分标题或内容。不含当前对话、进行中和待审批任务，删除后无法撤销。`,
  "tool.request": (l: Language, name: string) => l === "en" ? `The agent wants to use ${name}` : `Agent 计划执行工具 ${name}`,
  "agent.episode": (l: Language, text: string, tools: string, final: string) => l === "en"
    ? `Completed “${text}” using [${tools}]${final ? ": " + final : ""}`
    : `任务「${text}」使用工具 [${tools}] 完成${final ? "：" + final : ""}`,

  // Skill management
  "skill.unsupported": label("不支持的技能命令", "Unsupported skill command."),
  "skill.desktop": label("只能在本机管理技能", "Manage skills on the local desktop."),
  "skill.invalidCommand": label("命令 ID 无效", "Invalid command ID."),
  "skill.duplicate": label("命令 ID 已使用", "This command ID has already been used."),
  "skill.error": label("无法完成操作，请检查技能格式、目录和版本", "Check the skill format, directory and version, then try again."),
  "skill.unavailable": label("不可用", "Unavailable"),
  "skill.disabled": label("已停用", "Disabled"),
  "skill.manual": label("仅手动", "Manual only"),
  "skill.platform": label("不支持当前平台", "This platform is unsupported."),
  "skill.critical": label("暂不支持 critical 权限", "Critical permissions are unsupported."),
  "skill.file": label("文件类型或大小不受支持", "Unsupported file type or size."),
  "skill.fileChanged": label("文件已变化，请重新选择", "The file changed. Select it again."),
  "skill.read": label("读取技能文件失败", "Could not read the skill file."),
  "skill.yamlMissing": label("SKILL.md 缺少有效的 YAML 头", "SKILL.md needs a valid YAML header."),
  "skill.yamlInvalid": label("SKILL.md YAML 头解析失败", "Could not parse the YAML header in SKILL.md."),
  "skill.header": label("请检查 SKILL.md 中的 name（须与目录名一致）和 description", "Check the name and description in SKILL.md. The name must match the folder."),
  "skill.noInstructions": label("技能正文不能为空", "Skill instructions cannot be empty."),
  "skill.directoryMissing": label("版本目录丢失", "The version folder is missing."),
  "skill.entry": label("入口无效", "Invalid entry point."),
  "skill.entryPath": label("入口路径不安全", "Unsafe entry path."),
  "skill.entryEmpty": label("技能入口为空", "The skill entry file is empty."),
  "skill.folder": label("请选择普通目录", "Select a regular folder."),
  "skill.localFolder": label("请选择本机技能目录", "Select a local skill folder."),
  "skill.depth": label("技能目录层级过深", "The skill directory is nested too deeply."),
  "skill.filename": label("不安全的文件名", "Unsafe file name."),
  "skill.paths": label("路径重复或包内文件过多", "Duplicate paths or too many files in the package."),
  "skill.links": label("不允许链接或目录越界", "Links and paths outside the folder are not allowed."),
  "skill.size": label("缺少 SKILL.md 或正文过大", "SKILL.md is missing or too large."),
  "skill.resources": label("正文依赖包内资源，需要适配", "The instructions reference bundled resources that require integration."),
  "skill.manifest": label("内置技能清单无效", "Invalid built-in skill manifest."),
  "skill.integrity": label("内置技能校验失败", "Could not verify a built-in skill."),
  "skill.missing": label("缺少内置技能", "A built-in skill is missing."),
  "skill.incomplete": label("内置技能清单不完整", "The built-in skill manifest is incomplete."),
  "skill.metadata": label("元数据无效", "Invalid metadata."),
  "skill.corrupt": label("技能信息损坏", "Skill information is damaged."),
  "skill.managedDirectory": label("托管目录不可用", "The managed folder is unavailable."),
  "skill.invalid": label("清单或入口无效", "Invalid manifest or entry point."),
  "skill.notFound": label("技能不存在，请刷新", "Skill not found. Refresh the list."),
  "skill.refresh": label("技能已变化，请刷新", "The skill changed. Refresh the list."),
  "skill.version": label("版本已变化，请刷新", "The version changed. Refresh the list."),
  "skill.enable": label("技能不可用或已停用", "The skill is unavailable or disabled."),
  "skill.rescan": label("技能内容已变化，请重新扫描", "The skill contents changed. Scan again."),
  "skill.fix": label("请先解决技能异常", "Resolve the skill issue first."),
  "skill.limit": label("预览过多，请稍后再试", "Too many previews. Try again later."),
  "skill.absolute": label("请选择绝对路径", "Select an absolute path."),
  "skill.original": label("请选择原始技能目录", "Select the original skill folder."),
  "skill.reserved": label("内置技能 ID 已保留", "This ID is reserved for a built-in skill."),
  "skill.origin": label("同名技能来自其他目录", "A skill with this name comes from another folder."),
  "skill.fixConflict": label("请先解决 ID 冲突", "Resolve the ID conflict first."),
  "skill.expired": label("预览已过期，请重新选择", "This preview expired. Select the skill again."),
  "skill.stale": label("技能已变化，请重新预览", "The skill changed. Preview it again."),
  "skill.copy": label("托管副本校验失败", "Could not verify the managed copy."),
  "skill.rollback": label("目标版本不可用", "The selected version is unavailable."),
  "skill.dependencies": label("版本损坏或缺少依赖", "The version is damaged or has missing dependencies."),
  "skill.uninstall": label("仅可卸载托管技能", "Only managed skills can be uninstalled."),
  "skill.conflict": label("技能 ID 冲突", "Skill ID conflict."),
  "skill.gone": label("技能已丢失或损坏", "The skill is missing or damaged."),
  "skill.migrate": label("请通过导入原目录确认迁移", "Import the original folder to confirm migration."),
  "skill.reimport": label("文件已变化或损坏，请重新导入", "The files changed or are damaged. Import the skill again."),
  "skill.trigger": (l: Language, trigger: string) => l === "en" ? `Matched trigger “${trigger}”` : `匹配触发词「${trigger}」`,
  "skill.missingTool": (l: Language, name: string) => l === "en" ? `Missing tool: ${name}` : `缺少工具 ${name}`,
  "skill.restrictedTool": (l: Language, name: string) => l === "en"
    ? `Only the built-in self-management skill can use ${name}.` : `仅内置自管理技能可使用 ${name}`,
  "skill.environment": (l: Language, value: string) => l === "en"
    ? `Verify environment requirements: ${value}` : `需要确认环境依赖 ${value}`,
  "list.separator": label("，", ", "),

  // Image and model configuration
  "image.missing": label("未配置图片生成模型，请在「设置 -> 模型 -> 图片生成」中先添加并启用图片模型。", "Add and enable an image model under Settings → Models → Image Generation."),
  "image.attachments": label("生图直连仅支持图片附件，请移除其他文件。", "Direct image generation accepts only image attachments. Remove other files."),
  "image.limit": label("每次最多使用 4 张参考图，请减少图片数量。", "Use up to four reference images per request."),
  "image.qwen": label("当前通义文生图模型不支持参考图，请切换到 Qwen-Image-Edit 或 Qwen-Image-2.0。", "This Qwen image model does not support reference images. Switch to Qwen-Image-Edit or Qwen-Image-2.0."),
  "image.gemini": label("当前 Gemini 兼容接口或 Imagen 不支持参考图，请使用 Gemini 原生生图接口。", "This Gemini-compatible endpoint or Imagen model does not accept reference images. Use the native Gemini image endpoint."),
  "image.minimax": label("当前 MiniMax 文生图接口不支持通用参考图。", "This MiniMax text-to-image endpoint does not accept general reference images."),
  "image.mock": label("模拟生图模型无法处理参考图，请切换生图模型。", "The mock image model cannot process reference images. Switch image models."),
  "image.openai": label("当前生图接口不支持参考图，请切换到支持图片编辑的模型。", "This image endpoint does not accept reference images. Switch to a model that supports image editing."),
  "image.conflict": label("请只指定 size 或 aspectRatio", "Specify either size or aspectRatio."),
  "image.dimensions": label("size 应为宽x高", "Use WIDTHxHEIGHT for size."),
  "image.qualityType": label("quality 应为字符串", "quality must be a string."),
  "model.parameters": label("参数必须为对象", "Parameters must be an object."),
  "model.dimensions": label("图片宽高应在 64 到 16384 之间", "Image width and height must each be between 64 and 16384 pixels."),
  "model.count": label("生成数量", "Image count"),
  "model.size": label("图片尺寸", "Image size"),
  "model.sizeHint": label("宽x高，例如 1024x1024", "Width x height, for example 1024x1024"),
  "model.ratio": label("画面比例", "Aspect ratio"),
  "model.quality": label("生成质量", "Image quality"),
  "model.thinking": label("思考模式", "Thinking mode"),
  "model.effort": label("思考强度", "Reasoning effort"),
  "model.effortHint": label("仅在开启思考时生效", "Applies only when thinking is enabled"),
  "mock.result": label("根据工具返回结果整理结论。", "Summarizing the tool result."),
  "mock.reply": label("理解用户问题，准备用本地 mock 模型直接回复。", "Preparing a reply with the local mock model."),
  "image.tooLarge": (l: Language, n: number) => l === "en" ? `Reference image ${n} exceeds 10 MB.` : `参考图 ${n} 超过 10 MB。`,
  "image.upload": (l: Language, n: number) => l === "en" ? `Reference image ${n} is unavailable. Upload it again from this device.` : `参考图 ${n} 不可用，请从本机重新上传图片。`,
  "image.read": (l: Language, n: number) => l === "en" ? `Cannot read reference image ${n}. Upload it again.` : `参考图 ${n} 无法读取，请重新上传。`,
  "image.file": (l: Language, n: number) => l === "en" ? `Reference image ${n} must be a file of 10 MB or less.` : `参考图 ${n} 必须是 10 MB 以内的文件。`,
  "image.format": (l: Language, n: number) => l === "en" ? `Invalid reference image ${n}. Use a PNG, JPEG or WebP file of 10 MB or less.` : `参考图 ${n} 无效，请使用 10 MB 以内的 PNG、JPEG 或 WebP 图片。`,
  "image.qwenLimit": (l: Language, n: number) => l === "en" ? `The current Qwen model supports up to ${n} reference images.` : `当前通义模型最多支持 ${n} 张参考图。`,
  "image.qwenFailed": (l: Language, status: number) => l === "en" ? `Qwen image editing failed (HTTP ${status}).` : `通义图片编辑请求失败 HTTP ${status}`,
  "image.privacy": (l: Language, mode: string, endpoint: string) => l === "en"
    ? `Privacy mode ${mode} blocks the image endpoint (${endpoint}).` : `隐私模式 (${mode}) 禁止访问图片生成端点 (${endpoint})。`,
  "image.local": (l: Language, endpoint: string) => l === "en"
    ? `Privacy mode local_only blocks non-local endpoints (${endpoint}).` : `隐私模式 local_only 禁止访问非本机图片端点 (${endpoint})`,
  "image.lan": (l: Language, endpoint: string) => l === "en"
    ? `Privacy mode allow_lan blocks public endpoints (${endpoint}).` : `隐私模式 allow_lan 禁止访问公网云端图片端点 (${endpoint})`,
  "image.exact": (l: Language, size: string, choices: string) => l === "en"
    ? `This model cannot guarantee an exact size of ${size}. Available options: ${choices}.` : `当前模型无法保证精确尺寸 ${size}。可选规格 ${choices}`,
  "model.vision": (l: Language, model: string, status: number, detail: string) => l === "en"
    ? `The model "${model}" does not accept images. Switch to a vision model and try again. (HTTP ${status}: ${detail})`
    : `当前模型 "${model}" 不支持图片多模态输入，请切换支持视觉的模型（如 Gemini、GPT-4o、Claude、Qwen-VL、GLM-4V、Kimi Vision 等）后重试。（HTTP ${status}: ${detail}）`,
  "model.unknown": (l: Language, key: string, choices: string) => l === "en"
    ? `Unsupported parameter ${key}. Available parameters: ${choices}.` : `模型不支持参数 ${key}。可用参数 ${choices}`,
  "model.integer": (l: Language, key: string, min: number, max: number) => l === "en"
    ? `${key} must be an integer between ${min} and ${max}.` : `${key} 应为 ${min} 到 ${max} 的整数`,
  "model.string": (l: Language, key: string) => l === "en" ? `${key} must be a string.` : `${key} 应为字符串`,
  "model.enum": (l: Language, key: string, choices: string) => l === "en"
    ? `Available values for ${key}: ${choices}.` : `${key} 可选值为 ${choices}`,
  "mock.failed": (l: Language, result: string) => l === "en" ? `[Mock] Tool failed: ${result}` : `[Mock] 工具执行未成功：${result}`,
  "mock.completed": (l: Language, result: string) => l === "en" ? `[Mock] Task completed.\n${result}` : `[Mock] 已根据工具结果完成任务。\n${result}`,
  "mock.tool": (l: Language, name: string) => l === "en" ? `Calling ${name}.` : `识别到需要调用工具 ${name}。`,
  "mock.message": (l: Language, text: string) => l === "en"
    ? `[Mock Response] This is a simulated reply to “${text}”, streamed by Zora’s local mock model.`
    : `[Mock Response] 这是对您的指令“${text}”的模拟回复。Zora 本地 mock 模型正在流式输出。`,

  // Runtime failures and model health checks
  "agent.noInput": label("任务缺少用户输入", "Run requires user input"),
  "agent.noMessage": label("未找到正在生成的回复", "Missing open assistant message"),
  "agent.limit": label("已达到任务预算上限", "Budget exceeded"),
  "agent.denied": label("工具调用超出本轮允许的范围", "Tool call outside the current turn's permitted scope"),
  "agent.modelFailed": label("模型推理失败", "Model inference failed"),
  "agent.toolTrigger": label("工具调用缺少对应消息", "A tool call requires a triggering message"),
  "tool.unavailable": label("当前配置或隐私策略不允许使用此工具。", "Tool unavailable under current configuration or privacy policy."),
  "tool.error": label("工具执行失败", "Tool execution failed"),
  "tool.failure": label("工具调用失败", "Tool failed"),
  "tool.aborted": label("工具调用已中止", "Tool aborted"),
  "image.noPrompt": label("请为 image.generate 提供非空提示词。", "image.generate requires a non-empty prompt."),
  "image.empty": label("图片生成服务未返回图片。", "Image provider returned no images."),
  "model.noBody": label("模型未返回响应流。", "No response body stream found."),
  "model.mock": label("本地模拟模型", "Mock Local Model"),
  "model.endpoint": label("请提供服务地址和模型 ID", "endpoint and model_id are required"),
  "model.key": label("请提供 API 密钥", "api_key is required"),
  "model.timeout": label("图片服务连接测试超时", "Image endpoint probe timed out"),
  "model.empty": label("模型未返回内容", "Model returned empty response"),
  "model.simple": label("简单任务测试未返回内容", "Simple task probe returned empty"),
  "model.test": label("请先通过模型测试再添加模型", "model.test must succeed before model.add"),
  "model.probeInvalid": label("测试 ID 无效或已过期", "Unknown or expired probe_id"),
  "model.probeFailed": label("模型测试未通过", "Probe did not pass"),
  "model.probeExpired": label("测试结果已过期，请重新测试", "Probe expired; re-test required"),
  "model.probeChanged": label("模型配置已变更，请重新测试", "endpoint/api_key/model_id/provider/purpose changed after test; re-test required"),
  "agent.budget": (l: Language, name: string, limit: number) => l === "en"
    ? `Budget exceeded: ${name} (${limit})` : `已达到任务预算上限：${name}（${limit}）`,
  "agent.context": (l: Language, required: number, available: number, window: number) => l === "en"
    ? `Context budget exceeded: required ${required} tokens exceeds available input budget ${available} (window=${window}).`
    : `上下文超出预算。需要 ${required} 个词元，可用输入预算为 ${available}（上下文窗口 ${window}）。`,
  "agent.inference": (l: Language, error: string) => l === "en" ? `LLM inference failed: ${error}` : `模型推理失败：${error}`,
  "agent.privacy": (l: Language, model: string, mode: string) => l === "en"
    ? `Security Policy Violation: Model "${model}" is blocked under ${mode} mode.` : `隐私模式 ${mode} 不允许使用模型“${model}”。`,
  "tool.missing": (l: Language, name: string) => l === "en" ? `Tool not found: ${name}` : `找不到工具：${name}`,
  "tool.timeout": (l: Language, ms: number) => l === "en" ? `Tool timed out after ${ms}ms` : `工具执行超时（${ms} 毫秒）`,
  "tool.fileMissing": (l: Language, path: string) => l === "en" ? `File not found: ${path}` : `找不到文件：${path}`,
  "tool.persist": (l: Language, message: string) => l === "en"
    ? `Failed to persist tool outcome: ${message}` : `无法保存工具执行结果：${message}`,
  "model.auth": (l: Language, status: number) => l === "en" ? `Authentication failed (${status})` : `身份验证失败（${status}）`,
  "model.upstream": (l: Language, status: number) => l === "en" ? `Upstream error (${status})` : `上游服务错误（${status}）`,
  "model.http": (l: Language, status: number, message: string) => l === "en"
    ? `Model HTTP Error: ${status} - ${message}` : `模型请求失败（HTTP ${status}）：${message}`,

  // Built-in tools. The identifiers and argument names remain protocol values.
  "tool.file.read": label("读取工作区内的本地文件或已转存的产物（artifact://...）。支持按行（offset/limit）或按字符（charOffset/charLimit）分页。", "Read the contents of a local file within the workspace or an offloaded artifact URI (artifact://...). Supports line pagination (offset/limit) and character pagination (charOffset/charLimit)."),
  "tool.file.write": label("在工作区内新建或覆盖本地文本文件。", "Create or overwrite a local file with specific text content inside the workspace."),
  "tool.shell.run": label("在主机操作系统上执行本地命令。", "Execute a local shell command on the host operating system."),
  "tool.screen.capture": label("截取当前桌面并保存为 PNG。远程运行或隐私模式不是仅限本机时需要审批。", "Capture the current desktop screen to a PNG. Requires approval when the run is remote or privacy is not local-only."),
  "tool.image.generate": label("使用当前图片生成模型，根据文字提示生成图片。", "Generate image(s) from a text prompt using the configured image generation model."),
  "tool.memory.search": label("搜索 Zora 本地长期记忆中的事实、偏好、经历和笔记。可用于查找以往上下文或用户偏好。", "Search Zora's local long-term memory (facts, preferences, episodes, notes). Use when you need prior context or user preferences."),
  "tool.memory.write": label("将简明且已验证的事实、笔记或偏好写入本地长期记忆。禁止存储凭据或令牌。", "Persist a concise, verified fact, note, or user preference into Zora's local long-term memory. Never store secrets or tokens."),
  "tool.memory.delete": label("按 ID 软删除指定的记忆条目。", "Soft-delete a specific memory item by id so it is forgotten."),
  "tool.zora.status": label("查看本地 Zora 的运行状态与统计数据。", "Local Zora status and counts"),
  "tool.zora.history.preview": label("统计最后更新时间早于指定时间的非活动对话。", "Count inactive conversations before a local cutoff"),
  "tool.zora.history.delete": label("仅永久删除已审核的非活动对话。", "Permanently delete only reviewed inactive conversations"),

  //  Image providers
  "image.aborted": label("图片生成已中止", "Image generation aborted"),
  "image.emptyBase64": label("图片生成服务返回的 Base64 图片数据为空。", "Image API returned empty base64 image payload."),
  "image.downloadBlocked": label("隐私策略禁止访问图片下载地址。", "Privacy policy blocked image download URL"),
  "image.downloadRange": label("下载的图片大小超出允许范围。", "Downloaded image size out of allowed range."),
  "image.noInline": label("响应中没有图片 inlineData", "no image inlineData returned"),
  "image.noTaskId": label("缺少 task_id", "missing task_id"),
  "image.taskTimeout": label("等待 DashScope 返回图片生成结果超时。", "DashScope image generation timed out while polling task status."),
  "image.invalidUrls": label("DashScope 的生成结果中没有有效的图片地址。", "DashScope image results contained no valid image URLs."),
  "image.taskFailed": label("任务失败", "Task failed"),
  "image.taskPoll": label("查询 DashScope 任务状态失败", "DashScope task poll failed"),
  "image.api": label("图片生成服务", "Image API"),
  "image.endpointBlocked": label("隐私策略禁止访问图片生成服务。", "Privacy policy blocked the image endpoint."),
  "image.noResults": label("DashScope 任务已完成，但没有返回图片。", "DashScope task succeeded without output image results."),
  "error.unknown": label("未知错误", "Unknown error"),
  "image.unknownFormat": label("未知格式", "unknown format"),
  "image.generatedLimit": (l: Language, limit: number) => l === "en"
    ? `Generated image exceeds ${limit} byte limit.` : `生成的图片超过 ${limit} 字节的上限。`,
  "image.downloadLimit": (l: Language, limit: number) => l === "en"
    ? `Downloaded image exceeds ${limit} byte limit.` : `下载的图片超过 ${limit} 字节的上限。`,
  "image.downloadFailed": (l: Language, status: number) => l === "en"
    ? `Failed to download generated image (HTTP ${status}).` : `下载生成的图片失败（HTTP ${status}）。`,
  "image.unsupported": (l: Language, mime: string) => l === "en"
    ? `Downloaded resource is not a supported image (${mime}).` : `不支持下载的图片格式（${mime}）。`,
  "image.http": (l: Language, api: string, status: number, detail: string) => l === "en"
    ? `${api} HTTP ${status}: ${detail}` : `${api}（HTTP ${status}）：${detail}`,
  "image.apiError": (l: Language, api: string, code: number, detail: string) => l === "en"
    ? `${api} error (${code}): ${detail}` : `${api}错误（${code}）：${detail}`,
  "image.noData": (l: Language, api: string) => l === "en"
    ? `${api} returned no image data.` : `${api}未返回图片数据。`,
  "image.noPayload": (l: Language, api: string) => l === "en"
    ? `${api} item contains neither b64_json nor url.` : `${api}的响应中缺少 b64_json 和 url。`,
  "image.geminiEmpty": (l: Language, detail: string) => l === "en"
    ? `Gemini Image API returned no images (${detail}).` : `Gemini 图片生成服务未返回图片（${detail}）。`,
  "image.taskCreate": (l: Language, detail: string) => l === "en"
    ? `DashScope Image API failed to create task (${detail}).` : `DashScope 无法创建图片生成任务（${detail}）。`,
  "image.taskStatus": (l: Language, status: string, code: string, detail: string) => l === "en"
    ? `DashScope image task ${status} (${code}): ${detail}` : `DashScope 图片任务状态为 ${status}（${code}）：${detail}`,

  //  Device pairing
  "pairing.inactive": label("当前没有进行中的配对会话", "No active pairing session"),
  "pairing.expired": label("配对码已过期", "Pairing code expired"),
  "pairing.invalid": label("配对码无效", "Invalid pairing code"),

  //  Tool argument descriptions
  "argument.readPath": label("工作区根目录下的相对路径，或已转存工具输出的 artifact://... 地址。", "The relative path from the workspace root, or an artifact://... URI for offloaded tool output."),
  "argument.offset": label("可选的起始行号，从 1 计数，默认值为 1。适用于多行文件或产物。", "Optional 1-based starting line number (default 1). Recommended for multiline files or artifacts."),
  "argument.lineLimit": label("可选的最大返回行数，限定为 1 至 500 行。", "Optional maximum number of lines to return (clamped to 1..500)."),
  "argument.charOffset": label("可选的字符偏移量，从 0 计数。读取压缩或超长单行文件时用它替代 offset 和 limit。", "Optional 0-based character offset (use instead of offset/limit for minified or ultra-long single-line files)."),
  "argument.charLimit": label("按字符分页时可指定每页最多返回的字符数，限定为 1 至 8000，默认值为 3000。", "Optional maximum characters to return when paging by character (clamped to 1..8000, default 3000)."),
  "argument.writePath": label("工作区根目录下的相对文件路径。", "The relative path to the file from the workspace root."),
  "argument.writeContent": label("要写入文件的文本内容。", "The text content to write into the file."),
  "argument.shell": label("要执行的完整 Shell 命令。", "The exact shell command line string to run."),
  "argument.screen": label("可选的显示器标识，默认使用主屏幕。", "Optional display identifier. Default is the main screen."),
  "argument.memoryQuery": label("搜索文本，支持中文和英文。", "Search query text (supports Chinese and English)."),
  "argument.memoryLimit": label("最多返回的搜索结果数，默认值为 5。", "Max hits to return (default 5)."),
  "argument.memoryContent": label("要记住的简短文字。", "Concise text to remember."),
  "argument.memorySummary": label("可选的简短摘要，用于补充提示词。", "Optional short summary for prompt injection."),
  "argument.memoryId": label("记忆 ID，例如 mem_...。", "Memory ID (e.g. mem_...)."),
  "argument.imagePrompt": label("主体、风格、构图和光线。", "Subject, style, composition and lighting."),
};

type Key = keyof typeof messages;
type Arguments<K extends Key> = (typeof messages)[K] extends (language: Language, ...args: infer A) => string ? A : never;

/** Render a user-facing message in the active request or run locale, never at module initialization. */
export function t<K extends Key>(key: K, ...args: Arguments<K>): string {
  return Reflect.apply(messages[key], undefined, [currentLocale(), ...args]);
}
