<?php
declare(strict_types=1);
session_start(['cookie_httponly' => true, 'cookie_samesite' => 'Strict',
               'cookie_secure' => isset($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off']);
header("Content-Security-Policy: default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; form-action 'self'; base-uri 'none'");
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');
function h($v): string { return htmlspecialchars((string)$v, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'); }
$_SESSION['token'] ??= bin2hex(random_bytes(24));
$error = '';
$productos = [];
$filas = [];
try {
    $db = new PDO('pgsql:service=recepcion13', null, null, [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_EMULATE_PREPARES => false
    ]);
    if ($_SERVER['REQUEST_METHOD'] === 'POST') {
        $id = filter_input(INPUT_POST, 'producto', FILTER_VALIDATE_INT);
        $cantidad = filter_input(INPUT_POST, 'cantidad', FILTER_VALIDATE_INT);
        $token = $_POST['token'] ?? '';
        if (!is_string($token) || !hash_equals($_SESSION['token'], $token)) {
            http_response_code(403);
            $error = 'La sesión cambió. Vuelve a enviar el formulario.';
        } elseif (!$id || !$cantidad || $cantidad < 1 || $cantidad > 9999) {
            http_response_code(422);
            $error = 'Elige un producto y una cantidad entre 1 y 9999.';
        } else {
            $insertar = $db->prepare('INSERT INTO recepciones(producto_id,cantidad) SELECT id, ? FROM productos WHERE id = ?');
            $insertar->execute([$cantidad, $id]);
            if ($insertar->rowCount() === 1) {
                $_SESSION['token'] = bin2hex(random_bytes(24));
                $_SESSION['aviso'] = 'Recepción guardada.';
                header('Location: /', true, 303);
                exit;
            }
            $error = 'El producto seleccionado ya no está disponible.';
        }
    }
    $productos = $db->query('SELECT id,nombre FROM productos ORDER BY nombre')->fetchAll(PDO::FETCH_ASSOC);
    $filas = $db->query("SELECT r.id,p.nombre,r.cantidad,to_char(r.fecha AT TIME ZONE 'America/Santiago','DD/MM/YYYY HH24:MI') AS fecha FROM recepciones r JOIN productos p ON p.id=r.producto_id ORDER BY r.id DESC LIMIT 40")->fetchAll(PDO::FETCH_ASSOC);
} catch (PDOException $e) {
    http_response_code(503);
    error_log('recepcion13: error PostgreSQL, SQLSTATE '. $e->getCode());
    $error = 'El registro está temporalmente fuera de servicio. Intenta nuevamente.';
}
$aviso = $_SESSION['aviso'] ?? '';
unset($_SESSION['aviso']);
?>
<!doctype html><html lang="es-CL"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Recepción de mercadería</title>
<style>*{box-sizing:border-box}body{margin:0;color:#18302c;background:#f1f5f0;font:16px/1.5 system-ui}main{max-width:940px;margin:auto;padding:36px 20px}header{border-bottom:2px solid #265d4c}h1{font-size:clamp(28px,5vw,46px);margin:.2em 0}h2{font-size:23px}section{padding:24px;background:white;border:1px solid #c5d3ca;border-radius:12px;margin:20px 0}form{display:flex;gap:16px;align-items:end;flex-wrap:wrap}label{font-weight:600}select,input,button{display:block;padding:10px;border:1px solid #8a9f95;border-radius:5px;font:inherit;max-width:100%}button{background:#18543e;color:white;cursor:pointer}table{width:100%;border-collapse:collapse}th,td{text-align:left;border-bottom:1px solid #dbe4de;padding:9px 4px}.aviso{color:#146044}.error{color:#952d21}@media(max-width:500px){main{padding:15px 8px}section{padding:12px}th,td{font-size:14px}}</style>
<main><header><small>TI3062 · LOCAL DE DEMOSTRACIÓN</small><h1>Recepción de mercadería</h1><p>Registra las unidades recibidas y revisa los últimos ingresos del local.</p></header>
<?php if ($aviso): ?><p role="status" class="aviso"><?=h($aviso)?></p><?php endif; ?>
<?php if ($error): ?><p role="alert" class="error"><?=h($error)?></p><?php endif; ?>
<section><h2>Nueva recepción</h2><form method="post"><input type="hidden" name="token" value="<?=h($_SESSION['token'])?>">
<label>Producto<select name="producto" required><option value="">Seleccionar</option><?php foreach ($productos as $p): ?><option value="<?=h($p['id'])?>"><?=h($p['nombre'])?></option><?php endforeach; ?></select></label>
<label>Unidades<input name="cantidad" type="number" min="1" max="9999" required></label><button>Guardar recepción</button></form></section>
<section><h2>Últimas recepciones</h2><?php if ($filas): ?><table><thead><tr><th>Folio</th><th>Producto</th><th>Unidades</th><th>Fecha en Chile</th></tr></thead><tbody><?php foreach ($filas as $r): ?><tr><td><?=h($r['id'])?></td><td><?=h($r['nombre'])?></td><td><?=h($r['cantidad'])?></td><td><?=h($r['fecha'])?></td></tr><?php endforeach; ?></tbody></table><?php elseif (!$error): ?><p>Todavía no hay recepciones registradas.</p><?php endif; ?></section></main></html>
