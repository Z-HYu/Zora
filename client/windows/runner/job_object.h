#ifndef RUNNER_JOB_OBJECT_H_
#define RUNNER_JOB_OBJECT_H_

// Put the Flutter process in a Windows Job Object with
// JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE so sidecar children (Bun) die when
// the UI process exits or crashes. Nested-job failure is non-fatal.
bool AttachCurrentProcessToKillOnCloseJob();

#endif  // RUNNER_JOB_OBJECT_H_
