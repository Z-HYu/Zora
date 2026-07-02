import React, { useState } from 'react';
import { 
  History, 
  ShieldCheck, 
  Settings, 
  Terminal, 
  Search, 
  Play, 
  CheckCircle2, 
  AlertTriangle, 
  Loader2, 
  Send, 
  CornerDownLeft, 
  Laptop, 
  Cpu, 
  User, 
  ChevronRight, 
  ChevronDown,
  ExternalLink, 
  Copy, 
  Check, 
  Moon, 
  Sun, 
  Smartphone, 
  Database,
  Sliders,
  CheckCircle,
  XCircle,
  RefreshCw,
  Sparkles,
  Info,
  Folder,
  FolderOpen,
  Plus,
  Compass,
  Zap,
  ArrowLeft,
  Download,
  SidebarClose,
  SidebarOpen
} from 'lucide-react';

const INITIAL_FOLDERS = [
  {
    id: "folder_zora",
    name: "Zora 核心线程",
    isOpen: true,
    tasks: [
      {
        id: "task_001",
        title: "Parent Run for Events",
        time: "16:17",
        timeLabel: "2分钟前",
        status: "RUNNING",
        logs: [
          { id: "l1", time: "16:17:39", type: "info", text: "Run started" },
          { id: "l2", time: "16:17:40", type: "process", text: "Connecting to local event broker at localhost:8080..." },
          { id: "l3", time: "16:17:42", type: "success", text: "Successfully listening for native window change actions." },
          { id: "l4", time: "16:17:45", type: "info", text: "Received event: 'focus_changed' from 'zora_flutter' window." }
        ]
      },
      {
        id: "task_002",
        title: "Parent Run for Message",
        time: "16:17",
        timeLabel: "5分钟前",
        status: "RUNNING",
        logs: [
          { id: "l1", time: "16:17:39", type: "info", text: "Run started" },
          { id: "l2", time: "16:17:41", type: "process", text: "Initializing message listener queue..." },
          { id: "l3", time: "16:17:44", type: "info", text: "Waiting for local network messages..." }
        ]
      }
    ]
  },
  {
    id: "folder_test",
    name: "测试与清理任务",
    isOpen: true,
    tasks: [
      {
        id: "task_003",
        title: "测试任务：'清除无用文件'",
        time: "06-07 16:17",
        timeLabel: "2天前",
        status: "COMPLETED",
        logs: [
          { id: "l1", time: "16:17:39", type: "info", text: "Run started" },
          { id: "l2", time: "16:17:40", type: "process", text: "Scanning directory '/Users/admin/Downloads/temp_junk'..." },
          { id: "l3", time: "16:17:41", type: "info", text: "Found 24 orphan .tmp files (Total size: 142.4 MB)" },
          { id: "l4", time: "16:17:42", type: "process", text: "Executing removal: rm -rf /Users/admin/Downloads/temp_junk/*.tmp" },
          { id: "l5", time: "16:17:43", type: "success", text: "Clean up completed. 142.4 MB disk space recovered." }
        ]
      }
    ]
  },
  {
    id: "folder_security",
    name: "安全隔离审批 (待授权)",
    isOpen: true,
    tasks: [
      {
        id: "task_004",
        title: "清理任务: '1+1'",
        time: "06-07 16:15",
        timeLabel: "2周前",
        status: "WAITING_FOR_APPROVAL",
        logs: [
          { id: "l1", time: "16:15:48", type: "info", text: "Run started" },
          { id: "l2", time: "16:15:49", type: "process", text: "Requested task: Calculate locally '1+1'" },
          { id: "l3", time: "16:15:50", type: "warning", text: "Evaluation is ready. Action requires authorization to output." }
        ]
      },
      {
        id: "task_005",
        title: "清理任务: '你是谁'",
        time: "06-07 16:13",
        timeLabel: "2周前",
        status: "WAITING_FOR_APPROVAL",
        logs: [
          { id: "l1", time: "16:13:20", type: "info", text: "Run started" },
          { id: "l2", time: "16:13:21", type: "process", text: "Requested local response: Introduce identity" },
          { id: "l3", time: "16:13:22", type: "warning", text: "Security Gate: Needs administrator confirmation to execute local speaking agent." }
        ]
      },
      {
        id: "task_006",
        title: "清理任务: 'HI'",
        time: "06-07 16:12",
        timeLabel: "2周前",
        status: "WAITING_FOR_APPROVAL",
        logs: [
          { id: "l1", time: "16:12:51", type: "info", text: "Run started" },
          { id: "l2", time: "16:12:52", type: "warning", text: "Requires explicit user consent to unlock action loop 'HI'." }
        ]
      }
    ]
  }
];

export default function App() {
  const [folders, setFolders] = useState(INITIAL_FOLDERS);
  const [selectedTaskId, setSelectedTaskId] = useState(null); // null means showing Dashboard home
  const [activePage, setActivePage] = useState("chat"); // "chat" (main workspace), "settings" (modal/tab inside center)
  const [settingsTab, setSettingsTab] = useState("general"); // "general", "devices", "models"
  const [theme, setTheme] = useState("dark"); // matching modern dark workspace
  const [chatInput, setChatInput] = useState("");
  const [copiedCode, setCopiedCode] = useState("");
  const [searchQuery, setSearchQuery] = useState("");
  const [isGenerating, setIsGenerating] = useState(false);
  const [showNotification, setShowNotification] = useState(null);
  
  // Right Sidebar folding state (改动实现: 控制右侧映射指南可收起)
  const [isRightSidebarOpen, setIsRightSidebarOpen] = useState(true);

  const triggerNotification = (message, type = 'success') => {
    setShowNotification({ message, type });
    setTimeout(() => {
      setShowNotification(null);
    }, 4000);
  };

  const allTasks = folders.flatMap(f => f.tasks);
  const currentTask = allTasks.find(t => t.id === selectedTaskId);

  const toggleTheme = () => {
    setTheme(prev => prev === "dark" ? "light" : "dark");
    triggerNotification(`已切换到 ${theme === 'dark' ? '明亮' : '暗黑'} 主题`, 'info');
  };

  const handleCopyText = (text, label) => {
    const el = document.createElement('textarea');
    el.value = text;
    document.body.appendChild(el);
    el.select();
    document.execCommand('copy');
    document.body.removeChild(el);
    setCopiedCode(label);
    triggerNotification(`已复制代码段: ${label}`, 'success');
    setTimeout(() => setCopiedCode(""), 2000);
  };

  const toggleFolder = (folderId) => {
    setFolders(prev => prev.map(f => {
      if (f.id === folderId) {
        return { ...f, isOpen: !f.isOpen };
      }
      return f;
    }));
  };

  const handleApprove = (taskId) => {
    setFolders(prev => prev.map(f => {
      return {
        ...f,
        tasks: f.tasks.map(t => {
          if (t.id === taskId) {
            return {
              ...t,
              status: "COMPLETED",
              logs: [
                ...t.logs,
                { id: `app-${Date.now()}`, time: "16:18", type: "success", text: "Admin approved the execution payload. Task completed in secure sandbox." }
              ]
            };
          }
          return t;
        })
      };
    }));
    triggerNotification("任务授权通过，指令已在本地线程安全放行！");
  };

  const handleReject = (taskId) => {
    setFolders(prev => prev.map(f => {
      return {
        ...f,
        tasks: f.tasks.map(t => {
          if (t.id === taskId) {
            return {
              ...t,
              status: "FAILED",
              logs: [
                ...t.logs,
                { id: `app-${Date.now()}`, time: "16:18", type: "error", text: "Rejected by Administrator. Process terminated safely." }
              ]
            };
          }
          return t;
        })
      };
    }));
    triggerNotification("任务已被管理员驳回，正在重置本地指令指针", "error");
  };

  const handleSendPrompt = (e) => {
    if (e) e.preventDefault();
    if (!chatInput.trim()) return;

    const promptText = chatInput.trim();
    setChatInput("");
    setIsGenerating(true);

    const newTaskId = `task_${Date.now()}`;

    // Add immediate running state task to '测试与清理' folder
    setFolders(prev => prev.map(f => {
      if (f.id === "folder_test") {
        return {
          ...f,
          isOpen: true,
          tasks: [
            {
              id: newTaskId,
              title: `指令任务: '${promptText}'`,
              time: "Just now",
              timeLabel: "1秒前",
              status: "RUNNING",
              logs: [
                { id: "l-init", time: "16:18", type: "info", text: `正在连接到 Agent 环境，处理指令: "${promptText}"` },
                { id: "l-env", time: "16:18", type: "process", text: "正在建立沙盒沙箱管道与文件树校验..." }
              ]
            },
            ...f.tasks
          ]
        };
      }
      return f;
    }));

    setSelectedTaskId(newTaskId);
    setActivePage("chat");

    setTimeout(() => {
      // Simulate completing task
      setFolders(prev => prev.map(f => {
        if (f.id === "folder_test") {
          return {
            ...f,
            tasks: f.tasks.map(t => {
              if (t.id === newTaskId) {
                return {
                  ...t,
                  status: promptText.includes("安全") || promptText.includes("删除") ? "WAITING_FOR_APPROVAL" : "COMPLETED",
                  logs: [
                    ...t.logs,
                    { id: "l-succ", time: "16:18", type: "success", text: `成功评估运行脚本，并完成 Zora Flutter 本地执行！` }
                  ]
                };
              }
              return t;
            })
          };
        }
        return f;
      }));
      setIsGenerating(false);
      triggerNotification("Agent 计划分析完成，日志已输出！");
    }, 2000);
  };

  // Filter tasks in sidebar based on search query
  const matchesSearch = (taskTitle) => {
    if (!searchQuery) return true;
    return taskTitle.toLowerCase().includes(searchQuery.toLowerCase());
  };

  const pendingApprovalsCount = folders
    .flatMap(f => f.tasks)
    .filter(t => t.status === "WAITING_FOR_APPROVAL").length;

  return (
    <div className={`flex flex-col h-screen overflow-hidden text-sm transition-colors duration-200 ${theme === 'dark' ? 'bg-[#0F0F11] text-zinc-100' : 'bg-zinc-50 text-zinc-900'}`}>
      
      {/* Top OS Window Shell Header */}
      <div className={`flex items-center justify-between h-11 px-4 border-b select-none ${theme === 'dark' ? 'bg-[#151518]/90 border-zinc-800' : 'bg-white border-zinc-200'}`}>
        <div className="flex items-center gap-2">
          {/* OS Windows Dots */}
          <div className="flex gap-1.5 mr-2">
            <span className="w-3 h-3 rounded-full bg-red-500/40 hover:bg-red-500 cursor-pointer transition-colors" />
            <span className="w-3 h-3 rounded-full bg-yellow-500/40 hover:bg-yellow-500 cursor-pointer transition-colors" />
            <span className="w-3 h-3 rounded-full bg-green-500/40 hover:bg-green-500 cursor-pointer transition-colors" />
          </div>
          {/* Back/Forward and Download (matching the ref image) */}
          <div className="flex items-center gap-2 ml-4 text-zinc-500">
            <button className="hover:text-zinc-300 p-0.5"><ArrowLeft size={14} /></button>
            <button className="hover:text-zinc-300 opacity-30 p-0.5">➔</button>
            <span className="h-4 w-[1px] bg-zinc-800 mx-1" />
            <button className="hover:text-zinc-300 p-0.5"><Download size={14} /></button>
          </div>
        </div>
        
        {/* Top central indicator */}
        <div className="flex items-center gap-2 text-xs text-zinc-400">
          <span className="inline-block w-2 h-2 rounded-full bg-emerald-500 animate-pulse" />
          <span>本地节点状态: 正常运行 (127.0.0.1)</span>
        </div>

        {/* Quick controls */}
        <div className="flex items-center gap-2">
          {pendingApprovalsCount > 0 && (
            <span className="bg-amber-500/10 text-amber-500 border border-amber-500/20 px-2 py-0.5 rounded text-[10px] font-bold">
              {pendingApprovalsCount} 个审批挂起
            </span>
          )}

          <button 
            onClick={toggleTheme}
            className={`p-1.5 rounded-md transition-colors ${theme === 'dark' ? 'hover:bg-zinc-800 text-zinc-400' : 'hover:bg-zinc-100 text-zinc-600'}`}
            title="切换主题"
          >
            {theme === "dark" ? <Sun size={15} /> : <Moon size={15} />}
          </button>

          {/* 右上角映射代码助手显示/隐藏快速开关 (改动实现: 移动到导航栏最右侧) */}
          <button 
            onClick={() => {
              setIsRightSidebarOpen(!isRightSidebarOpen);
              triggerNotification(isRightSidebarOpen ? "Flutter 助手已收起" : "已展开 Flutter 助手", "info");
            }}
            className={`p-1.5 rounded-md transition-all ${
              isRightSidebarOpen 
                ? 'bg-[#151518] hover:bg-zinc-850 text-indigo-400 border border-indigo-500/25' 
                : (theme === 'dark' ? 'hover:bg-zinc-800 text-zinc-400' : 'hover:bg-zinc-100 text-zinc-600')
            }`}
            title={isRightSidebarOpen ? "收起 Flutter 代码助手" : "展开 Flutter 代码助手"}
          >
            {isRightSidebarOpen ? <SidebarClose size={15} /> : <SidebarOpen size={15} />}
          </button>
        </div>
      </div>

      {/* Main Grid Shell Layout */}
      <div className="flex flex-1 overflow-hidden relative">
        
        {/* ========================================================= */}
        {/* 左侧主导航栏 (High Fidelity matching image_f7f34d.jpg) */}
        {/* ========================================================= */}
        <div className={`w-[260px] flex flex-shrink-0 flex-col justify-between border-r select-none ${theme === 'dark' ? 'bg-[#121214] border-zinc-800' : 'bg-zinc-100 border-zinc-200'}`}>
          <div className="p-3 space-y-4 flex-1 overflow-y-auto custom-scrollbar">
            
            {/* Top tools section (新对话, 搜索, 插件, 自动化) */}
            <div className="space-y-0.5">
              <button 
                onClick={() => {
                  setSelectedTaskId(null);
                  setActivePage("chat");
                }}
                className={`w-full flex items-center justify-between px-3 py-2 rounded-lg text-xs font-medium transition-all ${
                  selectedTaskId === null && activePage === "chat"
                    ? 'bg-zinc-800/80 text-white' 
                    : 'text-zinc-400 hover:text-white hover:bg-zinc-800/30'
                }`}
              >
                <div className="flex items-center gap-2.5">
                  <Plus size={14} className="text-zinc-400" />
                  <span>新对话</span>
                </div>
              </button>

              <div className="relative pt-1.5 pb-1">
                <Search className="absolute left-3 top-[17px] h-3 w-3 text-zinc-500" />
                <input 
                  type="text" 
                  placeholder="搜索历史任务..." 
                  value={searchQuery}
                  onChange={(e) => setSearchQuery(e.target.value)}
                  className={`w-full pl-8 pr-3 py-1.5 text-[11px] rounded-md outline-none border transition-all ${
                    theme === 'dark' 
                      ? 'bg-zinc-900/60 border-zinc-800/80 text-zinc-200 focus:border-zinc-700' 
                      : 'bg-zinc-200/50 border-zinc-300 text-zinc-800 focus:border-zinc-400'
                  }`}
                />
              </div>

              <button className="w-full flex items-center gap-2.5 px-3 py-1.5 rounded-lg text-xs font-medium text-zinc-400 hover:text-white hover:bg-zinc-800/30">
                <Compass size={14} />
                <span>插件</span>
              </button>

              <button className="w-full flex items-center gap-2.5 px-3 py-1.5 rounded-lg text-xs font-medium text-zinc-400 hover:text-white hover:bg-zinc-800/30">
                <Zap size={14} />
                <span>自动化</span>
              </button>
            </div>

            <hr className="border-zinc-800/60 my-2" />

            {/* ========================================================= */}
            {/* 项目及运行历史 (Tree view matching image_f7f34d.jpg) */}
            {/* ========================================================= */}
            <div className="space-y-4">
              <div className="flex items-center justify-between px-2 text-[10px] font-semibold text-zinc-500 uppercase tracking-wider">
                <span>项目 / 运行历史</span>
                <span className="text-[9px] bg-zinc-800 text-zinc-400 px-1 py-0.2 rounded">Local</span>
              </div>

              {/* Folders and tasks list */}
              <div className="space-y-3">
                {folders.map(folder => (
                  <div key={folder.id} className="space-y-1">
                    
                    {/* Folder Row */}
                    <button 
                      onClick={() => toggleFolder(folder.id)}
                      className="w-full flex items-center justify-between px-2 py-1 text-xs text-zinc-400 hover:text-white transition-colors"
                    >
                      <div className="flex items-center gap-1.5">
                        {folder.isOpen ? <ChevronDown size={12} className="text-zinc-500" /> : <ChevronRight size={12} className="text-zinc-500" />}
                        {folder.isOpen ? <FolderOpen size={13} className="text-zinc-500" /> : <Folder size={13} className="text-zinc-500" />}
                        <span className="font-semibold">{folder.name}</span>
                      </div>
                      <span className="text-[10px] text-zinc-600">{folder.tasks.length}</span>
                    </button>

                    {/* Collapsible Tasks Tree */}
                    {folder.isOpen && (
                      <div className="pl-4 space-y-0.5 border-l border-zinc-800/80 ml-3.5 mt-0.5">
                        {folder.tasks
                          .filter(t => matchesSearch(t.title))
                          .map(task => {
                            const isSelected = task.id === selectedTaskId;
                            return (
                              <button
                                key={task.id}
                                onClick={() => {
                                  setSelectedTaskId(task.id);
                                  setActivePage("chat");
                                }}
                                className={`w-full flex items-center justify-between py-1.5 px-2 rounded-md transition-all text-left ${
                                  isSelected
                                    ? 'bg-indigo-600/15 text-indigo-400 font-medium'
                                    : 'text-zinc-400 hover:text-zinc-200 hover:bg-zinc-800/20'
                                }`}
                              >
                                <div className="flex items-center gap-1.5 min-w-0">
                                  {/* Status indicator bullet */}
                                  <span className={`w-1.5 h-1.5 rounded-full flex-shrink-0 ${
                                    task.status === 'RUNNING' ? 'bg-blue-500 animate-pulse' :
                                    task.status === 'COMPLETED' ? 'bg-emerald-500' :
                                    task.status === 'WAITING_FOR_APPROVAL' ? 'bg-amber-500 animate-bounce' : 'bg-red-500'
                                  }`} />
                                  <span className="text-[11px] truncate">{task.title}</span>
                                </div>
                                <span className="text-[9px] text-zinc-500/80 ml-1 flex-shrink-0 font-mono">
                                  {task.timeLabel}
                                </span>
                              </button>
                            );
                          })}
                      </div>
                    )}

                  </div>
                ))}
              </div>
            </div>

            {/* Chats section (对话) matching layout */}
            <hr className="border-zinc-800/60 my-2" />
            <div className="space-y-1">
              <span className="text-[10px] font-semibold text-zinc-500 uppercase tracking-wider block px-2 mb-1">对话</span>
              <div className="text-[11px] text-zinc-600 px-2 italic">暂无聊天</div>
            </div>

          </div>

          {/* Bottom Sidebar Action Center (设置与升级) */}
          <div className={`p-3 border-t ${theme === 'dark' ? 'border-zinc-800/60 bg-[#121214]' : 'border-zinc-200 bg-zinc-100'}`}>
            <div className="flex items-center justify-between">
              <button 
                onClick={() => setActivePage("settings")}
                className="flex items-center gap-2 text-xs font-semibold text-zinc-400 hover:text-white transition-colors"
              >
                <Settings size={14} />
                <span>系统设置</span>
              </button>
              
              <button 
                onClick={() => triggerNotification("已发起升级购买通道...", "info")}
                className="text-[10px] bg-indigo-600/20 hover:bg-indigo-600/30 text-indigo-400 px-2 py-1 rounded font-semibold border border-indigo-500/10 transition-colors"
              >
                💎 升级 Plus
              </button>
            </div>
          </div>
        </div>

        {/* ========================================================= */}
        {/* 核心工作区 (Main Workplace Area) */}
        {/* ========================================================= */}
        <div className="flex-1 flex flex-col overflow-hidden">
          
          {/* VIEW A: CHAT / CENTRAL WORKSPACE */}
          {activePage === "chat" && (
            <div className="flex-1 flex flex-col justify-between overflow-hidden relative">
              
              {/* If no selected task, show the beautiful brand prompt dashboard matching image_f7f34d.jpg */}
              {selectedTaskId === null ? (
                <div className={`flex-1 flex flex-col items-center justify-center p-8 text-center overflow-y-auto ${theme === 'dark' ? 'bg-[#0F0F11]' : 'bg-zinc-50'}`}>
                  
                  {/* Decorative element */}
                  <div className="relative flex items-center justify-center w-12 h-12 rounded-2xl bg-indigo-600/10 text-indigo-400 mb-6">
                    <Sparkles size={24} className="animate-pulse" />
                  </div>

                  {/* Main header text matching screenshot title style */}
                  <h1 className="text-2xl font-bold tracking-tight mb-2 max-w-lg leading-snug">
                    要在 Zora Node 中构建或运行什么？
                  </h1>
                  <p className="text-xs text-zinc-400 max-w-md mb-8 leading-relaxed">
                    向 Zora 本地智能体询问任何事。输入以执行清理、加载本地 LLM 容器、或者编排本地事件。
                  </p>

                  {/* Quick-run suggestion blocks resembling the ref image options */}
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-3 w-full max-w-lg mb-8">
                    <button 
                      onClick={() => setChatInput("帮我检查本地 CPU 负载并做一次垃圾清理")}
                      className={`p-3 rounded-xl border text-left text-xs transition-all ${
                        theme === 'dark' 
                          ? 'bg-zinc-900/40 border-zinc-800 hover:border-zinc-700 hover:bg-zinc-900/70' 
                          : 'bg-white border-zinc-200 hover:border-zinc-300'
                      }`}
                    >
                      <div className="font-semibold text-indigo-400 mb-1">🧹 磁盘清理建议</div>
                      <div className="text-zinc-400 text-[11px]">帮我检查本地 CPU 负载并做一次垃圾清理</div>
                    </button>

                    <button 
                      onClick={() => setChatInput("连接 to Ollama 本地 Llama3 容器")}
                      className={`p-3 rounded-xl border text-left text-xs transition-all ${
                        theme === 'dark' 
                          ? 'bg-zinc-900/40 border-zinc-800 hover:border-zinc-700 hover:bg-zinc-900/70' 
                          : 'bg-white border-zinc-200 hover:border-zinc-300'
                      }`}
                    >
                      <div className="font-semibold text-emerald-400 mb-1">🤖 连接本地 AI 模型</div>
                      <div className="text-zinc-400 text-[11px]">启动本地 Ollama 终端并挂载 Llama 模型</div>
                    </button>
                  </div>

                </div>
              ) : (
                /* Selected Task View with logs terminal and approval prompt */
                <div className="flex-1 flex flex-col overflow-hidden">
                  
                  {/* Header info bar */}
                  <div className={`p-4 border-b flex items-center justify-between ${theme === 'dark' ? 'bg-[#121214] border-zinc-800' : 'bg-white border-zinc-200'}`}>
                    <div>
                      <div className="flex items-center gap-2 mb-1">
                        <span className={`w-2.5 h-2.5 rounded-full ${
                          currentTask?.status === "RUNNING" ? 'bg-blue-500 animate-ping' :
                          currentTask?.status === "COMPLETED" ? 'bg-emerald-500' : 'bg-amber-500'
                        }`} />
                        <h2 className="font-bold text-sm text-zinc-100 dark:text-zinc-100">{currentTask?.title}</h2>
                        <span className="text-[10px] px-1.5 py-0.5 rounded font-mono bg-zinc-800 text-zinc-400">
                          {currentTask?.id}
                        </span>
                      </div>
                      <p className="text-[11px] text-zinc-400">本地运行宿主：Apple M2 Macbook Engine (127.0.0.1)</p>
                    </div>

                    <div className="flex gap-2">
                      <button 
                        onClick={() => setSelectedTaskId(null)}
                        className="px-2.5 py-1 text-xs rounded border border-zinc-700 hover:bg-zinc-800 text-zinc-300 transition-colors"
                      >
                        返回主控台
                      </button>
                    </div>
                  </div>

                  {/* Terminal Execution Sandbox view */}
                  <div className={`flex-1 p-5 overflow-y-auto font-mono text-xs space-y-4 ${theme === 'dark' ? 'bg-[#0A0A0B]' : 'bg-zinc-900 text-zinc-100'}`}>
                    
                    {/* Security warning card if pending */}
                    {currentTask?.status === "WAITING_FOR_APPROVAL" && (
                      <div className="p-4 rounded-xl border border-amber-500/20 bg-amber-500/5 text-amber-500/90 flex flex-col gap-2 font-sans mb-4">
                        <div className="flex gap-2 items-center">
                          <AlertTriangle size={15} />
                          <span className="font-bold">安全预警：该本地指令涉及写操作</span>
                        </div>
                        <p className="text-[11px]">
                          智能体请求执行特权动作或文件写入。授权后该动作将直接由 Zora Flutter 本地插件运行在您的真实宿主中。
                        </p>
                        <div className="flex gap-2 mt-1">
                          <button 
                            onClick={() => handleApprove(currentTask.id)}
                            className="px-3 py-1 bg-amber-500 hover:bg-amber-600 text-zinc-950 font-bold rounded text-[11px] transition-all"
                          >
                            授权放行并完成
                          </button>
                          <button 
                            onClick={() => handleReject(currentTask.id)}
                            className="px-3 py-1 border border-amber-500/30 hover:bg-amber-500/10 text-amber-500 rounded text-[11px] transition-all"
                          >
                            拒绝驳回
                          </button>
                        </div>
                      </div>
                    )}

                    {/* Sequential output logs */}
                    <div className="space-y-2">
                      <div className="text-[10px] text-zinc-500 uppercase tracking-wider mb-2 border-b border-zinc-800 pb-1 flex items-center gap-1.5">
                        <Terminal size={12} />
                        <span>Bash 控制台终端流</span>
                      </div>

                      {currentTask?.logs.map((log, idx) => (
                        <div key={log.id || idx} className="flex items-start gap-2.5 text-zinc-300">
                          <span className="text-zinc-600 select-none">[{log.time}]</span>
                          <div className="flex-1 leading-relaxed">
                            {log.type === 'success' && <span className="text-emerald-500">✔ {log.text}</span>}
                            {log.type === 'warning' && <span className="text-amber-500">⚠ {log.text}</span>}
                            {log.type === 'error' && <span className="text-red-500 font-bold">✖ {log.text}</span>}
                            {log.type === 'process' && <span className="text-cyan-400">⚡ {log.text}</span>}
                            {log.type === 'info' && <span className="text-zinc-300">ℹ {log.text}</span>}
                          </div>
                        </div>
                      ))}

                      {currentTask?.status === "RUNNING" && (
                        <div className="flex items-center gap-2 text-zinc-500 italic">
                          <span>[运行中...]</span>
                          <Loader2 size={11} className="animate-spin text-indigo-500" />
                          <span>正在等待本地操作系统底层进程返回...</span>
                        </div>
                      )}
                    </div>

                  </div>

                </div>
              )}

              {/* Integrated terminal output area resembling screenshot's bottom git terminal */}
              <div className={`p-4 border-t ${theme === 'dark' ? 'bg-[#151518]/60 border-zinc-800' : 'bg-white border-zinc-200'}`}>
                
                {/* Embedded Mini terminal resembling screenshot */}
                <div className={`p-3 rounded-xl font-mono text-xs mb-3 border ${theme === 'dark' ? 'bg-[#0B0B0C] border-zinc-800 text-zinc-400' : 'bg-zinc-100 border-zinc-300'}`}>
                  <div className="flex justify-between text-[10px] text-zinc-500 mb-1 border-b border-zinc-800 pb-1">
                    <span>Shell status: main [!]</span>
                    <span className="text-indigo-400 font-bold">zora_flutter Engine Terminal</span>
                  </div>
                  <div>$ git push origin main <span className="text-emerald-500">(100% complete)</span></div>
                  <div>$ zora-node-agent --sandbox=active</div>
                  <div className="text-zinc-600 text-[10px]">✔ node online | device mapping verified</div>
                </div>

                {/* Input form */}
                <form onSubmit={handleSendPrompt} className="relative flex items-center">
                  <input 
                    type="text"
                    value={chatInput}
                    onChange={(e) => setChatInput(e.target.value)}
                    disabled={isGenerating}
                    placeholder="输入指令，Agent 会直接加载到左侧树状项目与历史中..." 
                    className={`w-full py-3 pl-4 pr-16 text-xs rounded-xl border outline-none transition-all ${
                      theme === 'dark'
                        ? 'bg-[#121214] border-zinc-800 text-zinc-100 focus:border-indigo-500/50'
                        : 'bg-zinc-50 border-zinc-200 text-zinc-900 focus:border-indigo-500'
                    }`}
                  />
                  
                  {/* Action trigger Button */}
                  <button
                    type="submit"
                    disabled={isGenerating || !chatInput.trim()}
                    className="absolute right-2 px-3 py-1.5 rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white transition-all text-xs flex items-center gap-1.5 disabled:opacity-40"
                  >
                    {isGenerating ? (
                      <Loader2 size={13} className="animate-spin" />
                    ) : (
                      <>
                        <Send size={11} />
                        <span>规划</span>
                      </>
                    )}
                  </button>
                </form>
              </div>

            </div>
          )}

          {/* VIEW B: SETTINGS PANEL */}
          {activePage === "settings" && (
            <div className={`flex-1 flex overflow-hidden ${theme === 'dark' ? 'bg-[#0F0F11]' : 'bg-white'}`}>
              
              {/* Settings Internal Navigation */}
              <div className={`w-52 border-r p-4 space-y-1 ${theme === 'dark' ? 'bg-[#121214]/60 border-zinc-800' : 'bg-zinc-100/50 border-zinc-200'}`}>
                <div className="px-2 mb-3">
                  <span className="text-[10px] font-bold text-zinc-500 uppercase tracking-widest">设置目录</span>
                </div>
                
                <button
                  onClick={() => setSettingsTab("general")}
                  className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-all ${
                    settingsTab === "general"
                      ? 'bg-zinc-800 text-white shadow'
                      : 'text-zinc-400 hover:text-zinc-200'
                  }`}
                >
                  常规设置
                </button>

                <button
                  onClick={() => setSettingsTab("devices")}
                  className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-all ${
                    settingsTab === "devices"
                      ? 'bg-zinc-800 text-white shadow'
                      : 'text-zinc-400 hover:text-zinc-200'
                  }`}
                >
                  设备管理 (Devices)
                </button>

                <button
                  onClick={() => setSettingsTab("models")}
                  className={`w-full text-left px-3 py-2 rounded-lg text-xs font-medium transition-all ${
                    settingsTab === "models"
                      ? 'bg-zinc-800 text-white shadow'
                      : 'text-zinc-400 hover:text-zinc-200'
                  }`}
                >
                  模型大脑 (Models)
                </button>

                <div className="pt-8">
                  <button 
                    onClick={() => setActivePage("chat")}
                    className="w-full text-center px-3 py-1.5 rounded-lg text-xs font-semibold bg-indigo-600 text-white hover:bg-indigo-500 transition-colors"
                  >
                    确认返回主页
                  </button>
                </div>
              </div>

              {/* Settings workspace area */}
              <div className="flex-1 p-8 overflow-y-auto max-w-2xl space-y-6">
                
                {settingsTab === "general" && (
                  <div className="space-y-6">
                    <div>
                      <h2 className="text-base font-bold">通用常规设置</h2>
                      <p className="text-xs text-zinc-400">设定本地 Zora Node 的端口、工作沙盒及安全防护。</p>
                    </div>

                    <div className="space-y-4">
                      <div className="grid gap-1.5">
                        <label className="text-xs font-semibold text-zinc-400">Node 自定义主机名</label>
                        <input 
                          type="text" 
                          defaultValue="Zora-Redesign-Macbook"
                          className="p-2 rounded-lg text-xs border border-zinc-800 bg-zinc-900 text-zinc-100 outline-none"
                        />
                      </div>

                      <div className="grid gap-1.5">
                        <label className="text-xs font-semibold text-zinc-400">Flutter API 连接监听端口</label>
                        <input 
                          type="text" 
                          defaultValue="8080"
                          className="p-2 rounded-lg text-xs border border-zinc-800 bg-zinc-900 text-zinc-100 outline-none"
                        />
                      </div>
                    </div>
                  </div>
                )}

                {settingsTab === "devices" && (
                  <div className="space-y-6">
                    <div>
                      <h2 className="text-base font-bold">本地与多终端边缘设备</h2>
                      <p className="text-xs text-zinc-400">此处聚合了连通在同一局域网下的智能终端，Agent 可以通过通道操作设备。</p>
                    </div>

                    <div className="space-y-3">
                      <div className="p-3 rounded-xl border border-zinc-800 bg-zinc-900/40 flex items-center justify-between">
                        <div className="flex items-center gap-2.5">
                          <Laptop size={16} className="text-indigo-400" />
                          <div>
                            <div className="font-semibold text-xs">MacBook Pro Host (当前物理端)</div>
                            <div className="text-[10px] text-zinc-500">127.0.0.1 (本地)</div>
                          </div>
                        </div>
                        <span className="text-[10px] text-emerald-500 bg-emerald-500/10 px-2 py-0.5 rounded">在线</span>
                      </div>

                      <div className="p-3 rounded-xl border border-zinc-800 bg-zinc-900/40 opacity-50 flex items-center justify-between">
                        <div className="flex items-center gap-2.5">
                          <Smartphone size={16} className="text-zinc-500" />
                          <div>
                            <div className="font-semibold text-xs">Companion Mobile iPad</div>
                            <div className="text-[10px] text-zinc-500">192.168.1.102</div>
                          </div>
                        </div>
                        <span className="text-[10px] text-zinc-500 bg-zinc-800 px-2 py-0.5 rounded">离线</span>
                      </div>
                    </div>
                  </div>
                )}

                {settingsTab === "models" && (
                  <div className="space-y-6">
                    <div>
                      <h2 className="text-base font-bold">LLM 智能体规划器大脑</h2>
                      <p className="text-xs text-zinc-400">选择您本地或云端计算大模型的优先级。</p>
                    </div>

                    <div className="space-y-3">
                      <div className="p-4 rounded-xl border border-indigo-500/25 bg-indigo-500/5 space-y-3">
                        <div className="flex justify-between items-center">
                          <div className="flex items-center gap-2">
                            <Database size={16} className="text-indigo-400" />
                            <span className="font-bold text-xs">Gemini 2.5 Flash</span>
                          </div>
                          <span className="text-[10px] bg-indigo-500 text-white px-1.5 py-0.5 rounded font-bold">默认开启</span>
                        </div>
                        <p className="text-[11px] text-zinc-400">推荐在具备网络条件时运行，提供秒级的端到端动作日志规划与推导。</p>
                      </div>

                      <div className="p-4 rounded-xl border border-zinc-800 bg-zinc-900/40 hover:border-zinc-700 transition-colors cursor-pointer">
                        <div className="flex justify-between items-center">
                          <div className="flex items-center gap-2">
                            <Cpu size={16} className="text-zinc-400" />
                            <span className="font-bold text-xs">Local Ollama Llama-3-8B</span>
                          </div>
                          <span className="text-[10px] text-zinc-500">可连通</span>
                        </div>
                      </div>
                    </div>
                  </div>
                )}

              </div>
            </div>
          )}

        </div>

        {/* ========================================================= */}
        {/* 右侧极其高价值的 Flutter shadcn_ui 映射代码助手 (改动实现：支持收起) */}
        {/* ========================================================= */}
        <div 
          className={`h-full flex flex-col justify-between transition-all duration-300 ease-in-out border-l select-none overflow-hidden ${
            isRightSidebarOpen 
              ? 'w-[280px] opacity-100' 
              : 'w-0 opacity-0 border-l-0'
          } ${theme === 'dark' ? 'bg-[#121214] border-zinc-800' : 'bg-zinc-100'}`}
        >
          {/* Internal Sidebar Content */}
          <div className="p-4 space-y-4 overflow-y-auto flex-1 custom-scrollbar min-w-[280px]">
            <div className="flex items-center justify-between pb-2 border-b border-zinc-800">
              <div className="flex items-center gap-2">
                <Info size={14} className="text-indigo-400" />
                <h2 className="font-bold text-xs uppercase tracking-wider">Flutter 映射代码指南</h2>
              </div>
              {/* 收起按钮 */}
              <button 
                onClick={() => {
                  setIsRightSidebarOpen(false);
                  triggerNotification("已收起助手面板", "info");
                }}
                className={`p-1 rounded transition-colors ${theme === 'dark' ? 'hover:bg-zinc-800 text-zinc-400' : 'hover:bg-zinc-200 text-zinc-600'}`}
                title="折叠助手面板"
              >
                <ChevronRight size={14} />
              </button>
            </div>
            
            <p className="text-[11px] text-zinc-400 leading-relaxed">
              根据您的重构调整，以下是直接在 Flutter 中实现 **“树状折叠项目侧边栏 + 内置终端”** 的 `shadcn_ui` 经典代码：
            </p>

            {/* Design Token Code block */}
            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <span className="text-[10px] font-bold text-indigo-400">1. 折叠树组件 (Folder tree)</span>
                <button 
                  onClick={() => handleCopyText(flutterFolderTreeCode, "Flutter Folders")}
                  className="p-1 rounded hover:bg-zinc-800 text-zinc-500 hover:text-white"
                >
                  <Copy size={11} />
                </button>
              </div>
              <pre className="p-3 rounded-lg bg-zinc-950 text-[10px] font-mono text-zinc-300 overflow-x-auto max-h-40 border border-zinc-800">
                {flutterFolderTreeCode}
              </pre>
            </div>

            {/* Layout Widget Map Code block */}
            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <span className="text-[10px] font-bold text-indigo-400">2. 设置多选项卡 (Tabs)</span>
                <button 
                  onClick={() => handleCopyText(flutterTabsCode, "Flutter Tabs")}
                  className="p-1 rounded hover:bg-zinc-800 text-zinc-500 hover:text-white"
                >
                  <Copy size={11} />
                </button>
              </div>
              <pre className="p-3 rounded-lg bg-zinc-950 text-[10px] font-mono text-zinc-300 overflow-x-auto max-h-40 border border-zinc-800">
                {flutterTabsCode}
              </pre>
            </div>

          </div>

          {/* Assistant Footnote */}
          <div className="p-4 border-t border-zinc-800 text-[10px] text-zinc-500 space-y-1 min-w-[280px]">
            <p>Zora Flutter 智能体重构大师</p>
            <p>完美集成树状折叠历史与终端面板</p>
          </div>
        </div>

        {/* ========================================================= */}
        {/* Floating Toggle Button when folded (收起后在右边缘浮现的轻量手柄) */}
        {/* ========================================================= */}
        {!isRightSidebarOpen && (
          <button
            onClick={() => {
              setIsRightSidebarOpen(true);
              triggerNotification("已打开代码助手面板", "success");
            }}
            className={`fixed right-0 top-1/2 -translate-y-1/2 z-40 py-3 px-1 rounded-l-md border-y border-l shadow-lg transition-all flex flex-col items-center gap-1.5 animate-slide-in-right ${
              theme === 'dark' 
                ? 'bg-[#151518] hover:bg-zinc-800 border-zinc-800 text-zinc-400 hover:text-white' 
                : 'bg-white hover:bg-zinc-50 border-zinc-300 text-zinc-600 hover:text-zinc-950'
            }`}
            title="展开 Flutter 代码助手"
          >
            <ChevronRight size={13} className="rotate-180 text-indigo-400 animate-pulse" />
            <span className="text-[9px] [writing-mode:vertical-lr] tracking-widest uppercase font-bold py-1">CODE HELP</span>
          </button>
        )}

      </div>
    </div>
  );
}

// ==========================================
// Flutter Code Snippets
// ==========================================

const flutterFolderTreeCode = `// 在 Flutter 中配合 ExpansionTile 或 ExpansionCard
// 创建折叠式的树状任务历史
Widget buildFolderTree(BuildContext folderData) {
  return ShadcnAccordion(
    initialValue: 'folder_zora',
    items: [
      ShadcnAccordionItem(
        value: 'folder_zora',
        trigger: Row(
          children: [
            Icon(LucideIcons.folderOpen, size: 14),
            SizedBox(width: 8),
            Text("Zora 核心线程"),
          ],
        ),
        content: Column(
          children: [
            ShadcnButton.ghost(
              size: ShadcnButtonSize.sm,
              onPressed: () => loadTask("task_001"),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.between,
                children: [
                  Text("Parent Run for Events"),
                  Text("2分钟前", style: TextStyle(fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}`;

const flutterTabsCode = `// 设置页面内嵌套 3 栏 Tabs 对应设备的 Model 大脑
Widget buildSettingsTabs() {
  return ShadcnTabs(
    defaultValue: 'general',
    tabs: [
      ShadcnTab(
        value: 'general',
        content: buildGeneralSettings(),
      ),
      ShadcnTab(
        value: 'devices',
        content: buildDevicesList(),
      ),
      ShadcnTab(
        value: 'models',
        content: buildModelsSelector(),
      ),
    ],
  );
}`;