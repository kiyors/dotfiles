-- Program-resume rules.
--
-- Rex's built-in rules are enabled by default: sessions are restored, and
-- programs that report a resume command come back where they were. Settings
-- here change those rules rather than starting from an empty list.
--
-- Examples:
--
-- Only resume Claude Code from project directories:
-- rex.set("resume.trust.claude.dir", { "~/dotfiles", "~/code" })
--
-- Never resume Codex:
-- rex.set("resume.trust.codex", false)
--
-- Bring Claude Code back without an unsafe flag:
-- rex.set("resume.trust.claude.flags.--dangerously-skip-permissions", "drop")

-- Resume an SSH session after a Rex restart. This trusts one host argument,
-- plus -A and -p; a remote command such as `ssh host ls` is not resumed.
rex.set("resume.trust.ssh", {
  command = { "ssh", rex.match.any },
  flags = {
    ["-A"] = "keep",
    ["-p"] = { "keep", values = 1 },
  },
  detect = true,
})
