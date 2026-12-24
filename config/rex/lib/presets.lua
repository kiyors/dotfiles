-- Declarative roots, crucible template ordering, and interactive CLI presets
-- used by project/directory/clone actions.

return {
  roots = {
    { label = "workspace", path = "~/workspace", detail = "work" },
    { label = "personal/projects", path = "~/personal/projects", detail = "personal" },
    { label = "personal/playground", path = "~/personal/playground", detail = "sandbox" },
    { label = "personal", path = "~/personal", detail = "general" },
  },

  crucible_templates = {
    "empty",
    "rust",
    "node",
    "bun",
    "python",
    "uv",
    "go",
    "nix",
    "zig",
    "deno",
    "elm",
    "c-cpp",
    "default",
  },

  scaffold_commands = {
    {
      id = "pnpm create astro@latest .",
      title = "Astro (pnpm)",
      detail = "web",
      icon = "globe",
    },
    {
      id = "pnpm create vite@latest .",
      title = "Vite (pnpm)",
      detail = "web",
      icon = "code",
    },
    {
      id = "pnpm create next-app@latest .",
      title = "Next.js (pnpm)",
      detail = "web",
      icon = "globe",
    },
    {
      id = "pnpm create t3-app@latest .",
      title = "T3 App (pnpm)",
      detail = "web",
      icon = "code",
    },
    {
      id = "bun init",
      title = "Bun",
      detail = "js/ts",
      icon = "package",
    },
    {
      id = "cargo init",
      title = "Rust (cargo)",
      detail = "rust",
      icon = "code",
    },
    {
      id = "uv init .",
      title = "Python (uv)",
      detail = "python",
      icon = "code",
    },
    {
      id = "go mod init",
      title = "Go module",
      detail = "go",
      icon = "code",
    },
  },
}
