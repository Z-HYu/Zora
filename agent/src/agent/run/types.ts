import type { ContentPart, PrivacyMode } from '../../events/protocol';
import type { Locale } from '../../i18n/locale';
import type { RunBudgets, RunState } from './state';

/** 创建一轮任务所需的输入和执行选项。同一会话一次只能有一个未结束的任务。 */
export interface CreateRunInput {
  /** 本轮提示和错误信息使用的语言，默认沿用发起命令时的语言。 */
  locale?: Locale;
  /** 本轮可指定或禁用技能，省略时由路由自动选择。 */
  skillSelection?: RunState['skillSelection'];
  /** 本轮唯一标识，省略时生成 UUID。重复使用已有标识会导致创建失败。 */
  runId?: string;
  /** 所属会话的标识，省略时新建会话。已删除的会话标识不可复用。 */
  threadId?: string;
  /** 发起命令的用户标识，默认为 `user_local`。 */
  userId?: string;
  /** 执行任务的设备标识，默认为 `device_local`。 */
  deviceId?: string;
  /** 是否由配对设备远程发起，默认为本地发起。 */
  remote?: boolean;
  /** 是否来自浏览器客户端，用于限制本地图片访问和自管理操作。 */
  browser?: boolean;
  /** 本轮用户输入。首个文本片段作为消息正文，图片和文件片段作为附件。 */
  input: ContentPart[];
  /** 约束模型访问和工具调用的隐私策略，默认为 `local_only`。 */
  privacyMode?: PrivacyMode;
  /** 本轮的模型标识，默认沿用会话上一轮的选择。两者均未指定时使用全局默认模型。 */
  modelId?: string;
  /** 覆盖模型的上下文窗口大小，单位为 token，包含为输出预留的空间。 */
  contextWindow?: number;
  /** 本轮是否允许模型生成滚动摘要，优先于运行器和环境变量的配置。 */
  enableLlmCompaction?: boolean;
  /** 按字段覆盖本轮的默认执行预算，未提供的字段沿用 `DEFAULT_BUDGETS`。 */
  budgets?: Partial<RunBudgets>;
}
