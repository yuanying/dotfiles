import assert from 'node:assert/strict';
import fs from 'node:fs';
const policy = JSON.parse(fs.readFileSync(process.argv[2] ?? new URL('../pi/config/pi-verdict.json', import.meta.url)));
const rules = policy.allow.map(source => new RegExp(source));
const allowed = command => rules.some(rule => rule.test(command));
if (process.argv[2]) {
  const helper = `${process.env.HOME}/bin/herdr-task-worktree`;
  const args = ' --repo /repo --path /task/worktrees/branch --branch feature --base abc123';
  assert.ok(allowed(helper + args));
  assert.ok(!policy.allow.some(rule => rule.includes('__HOME_REGEX__')));
  const scripts = `${process.env.HOME}/src/github.com/yuanying/herdr-tasks/scripts`;
  const prompt = `${scripts}/backend.sh prompt /task work-task "worker として ADR を作成し、push・PR 作成してください。\n実装とマージはしないでください。"`;
  assert.ok(allowed(prompt));
  for (const dir of ['.agents/skills/herdr-tasks', '.claude/skills/herdr-tasks']) {
    assert.ok(allowed(`${process.env.HOME}/${dir}/scripts/write-task-agents.sh /task`));
  }
  assert.ok(allowed(`${scripts}/install-skill.sh`));
  for (const command of [
    `${scripts}/../other.sh`,
    `${scripts}/nested/other.sh`,
    `${scripts}/other.py`,
    `${scripts}/backend.sh prompt /task work-task "$PROMPT"`,
    `${scripts}/backend.sh prompt /task work-task "$(other)"`,
    `${scripts}/backend.sh prompt /task work-task "\u0060other\u0060"`,
    `${scripts}/backend.sh prompt /task work-task "hello"; other`,
    `${scripts}/backend.sh prompt /task work-task "hello" && other`,
    `${scripts}/backend.sh prompt /task work-task "hello" | sh`,
    `${scripts}/backend.sh prompt /task work-task "hello" > /tmp/output`,
    `${scripts}/backend.sh prompt /task work-task "hello"\nother`,
    `${scripts}/backend.sh prompt /task work-task "unterminated`,
    prompt.replace('herdr-tasks/scripts', 'other/scripts'),
    prompt.replace('home.test+', 'homeXtest'),
  ]) assert.ok(!allowed(command), command);
  const root = `${process.env.HOME}/.local/state/herdr-tasks`;
  const prefix = 'git -C /home/user/src/github.com/user/repo worktree remove ';
  const target = `${root}/test-agent-startup/worktrees/test-agent-startup`;
  for (const path of [target, `'${target}'`, `"${root}/#42-task/worktrees/issue-42-task"`]) {
    assert.ok(allowed(prefix + path), prefix + path);
  }
  for (const command of [
    prefix + '/tmp/worktrees/branch',
    prefix + '/home/another-user/.local/state/herdr-tasks/task/worktrees/branch',
    prefix + root,
    prefix + `${root}/task`,
    prefix + `${root}/task/notes/branch`,
    prefix + `${root}/../outside/worktrees/branch`,
    prefix + `${root}/task/worktrees/../branch`,
    prefix + `${target}/extra`,
    prefix + target.replace('home.test+', 'homeXtest'),
    prefix + target + ' --force',
    prefix + '--force ' + target,
    prefix + target + ' /tmp/other',
    prefix + target + '; other',
    prefix + target + ' && other',
    prefix + target + '\n',
    prefix + '$TASK_DIR/worktrees/branch',
    prefix + `'${target}"`,
  ]) assert.ok(!allowed(command), command);
  for (const command of [
    '/home/another-user/bin/herdr-task-worktree' + args,
    helper.replace('home.test+', 'homeXtest') + args,
    helper + args + '; other',
    helper + args + '\n',
    helper + ' --repo $REPO',
  ]) assert.ok(!allowed(command), command);
}
assert.ok(allowed('~/bin/herdr-task-worktree --repo /repo --path /task/worktrees/branch --branch feature --base abc123'));
// The task helpers remain trusted, but the terminal CLI no longer is.
for (const command of [
  'herdr agent list',
  'herdr workspace create --cwd /task',
  'herdr pane send-keys --pane pane-id Enter',
  'herdr tab close w14:t2',
  '/usr/local/bin/herdr tab close wA:tB',
  'herdr worktree list',
  '~/bin/herdr-task-worktree --repo /repo; other',
  'git worktree add /outside',
]) assert.ok(!allowed(command), command);
