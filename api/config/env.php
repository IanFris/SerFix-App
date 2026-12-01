<?php
// ====================================================================
// SerFix Backend - Environment configuration
// Urutan prioritas: environment variable server (SetEnv / OS) lalu
// file api/config/.env (KEY=VALUE per baris, tidak ikut di-commit).
// ====================================================================

if (!function_exists('serfixEnv')) {
    function serfixEnv(string $key, ?string $default = null): ?string {
        static $fileValues = null;

        $value = getenv($key);
        if ($value === false) {
            $value = $_SERVER[$key] ?? $_ENV[$key] ?? null;
        }
        if (is_string($value) && $value !== '') {
            return $value;
        }

        if ($fileValues === null) {
            $fileValues = [];
            $path = __DIR__ . '/.env';
            if (is_readable($path)) {
                foreach (file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [] as $line) {
                    $line = trim($line);
                    if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) {
                        continue;
                    }
                    [$name, $raw] = array_map('trim', explode('=', $line, 2));
                    if (strlen($raw) >= 2 && ($raw[0] === '"' || $raw[0] === "'") && $raw[-1] === $raw[0]) {
                        $raw = substr($raw, 1, -1);
                    }
                    $fileValues[$name] = $raw;
                }
            }
        }

        $fromFile = $fileValues[$key] ?? '';
        return $fromFile !== '' ? $fromFile : $default;
    }

    function serfixIsProduction(): bool {
        return strtolower((string)serfixEnv('SERFIX_ENV', 'development')) === 'production';
    }
}
