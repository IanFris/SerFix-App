<?php
// ====================================================================
// SerFix Backend - Database Connection (PDO)
// Kredensial dibaca dari environment (SERFIX_DB_*) atau api/config/.env.
// Nilai bawaan hanya untuk pengembangan lokal (Laragon/XAMPP).
// ====================================================================

require_once __DIR__ . '/env.php';

class Database {
    private ?PDO $conn = null;

    public function getConnection(): ?PDO {
        $this->conn = null;
        $host = serfixEnv('SERFIX_DB_HOST', 'localhost');
        $port = serfixEnv('SERFIX_DB_PORT', '3306');
        $name = serfixEnv('SERFIX_DB_NAME', 'serfix_db');
        $username = serfixEnv('SERFIX_DB_USER', 'root');
        $password = serfixEnv('SERFIX_DB_PASSWORD', '');
        try {
            if (serfixIsProduction() && ($username === 'root' || $password === '')) {
                throw new PDOException('Kredensial database produksi belum dikonfigurasi (SERFIX_DB_USER/SERFIX_DB_PASSWORD).');
            }
            $dsn = "mysql:host={$host};port={$port};dbname={$name};charset=utf8mb4";
            $options = [
                PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES   => false,
            ];
            $this->conn = new PDO($dsn, $username, (string)$password, $options);
        } catch (PDOException $exception) {
            error_log($exception->getMessage());
            header("Content-Type: application/json; charset=UTF-8");
            http_response_code(500);
            echo json_encode([
                "status"  => "error",
                "message" => "Server SerFix sedang bermasalah. Coba lagi beberapa menit lagi.",
                "data"    => null
            ]);
            exit;
        }
        return $this->conn;
    }
}
?>
