#include "job_object.h"

#include <windows.h>

namespace {

HANDLE g_job = nullptr;

}  // namespace

bool AttachCurrentProcessToKillOnCloseJob() {
  if (g_job) {
    return true;
  }

  g_job = CreateJobObjectW(nullptr, nullptr);
  if (!g_job) {
    return false;
  }

  JOBOBJECT_EXTENDED_LIMIT_INFORMATION info = {};
  info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  if (!SetInformationJobObject(g_job, JobObjectExtendedLimitInformation, &info,
                               sizeof(info))) {
    CloseHandle(g_job);
    g_job = nullptr;
    return false;
  }

  // Keep g_job open for the process lifetime. Closing it would kill us too.
  if (!AssignProcessToJobObject(g_job, GetCurrentProcess())) {
    CloseHandle(g_job);
    g_job = nullptr;
    return false;
  }

  return true;
}
