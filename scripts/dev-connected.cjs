const { spawn, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { isIPv4, createServer } = require('node:net');
const { apiReady, warmExpoBundles, waitExpoTunnel } = require('./expo-ready.cjs');
const { startExpoProcess } = require('./expo-process.cjs');

const root = path.resolve(__dirname, '..');
const apiDirectory = path.join(root, 'apps/api');
const expoDirectory = path.join(root, 'apps/mobile');
const python = path.join(
  apiDirectory,
  process.platform === 'win32' ? '.venv/Scripts/python.exe' : '.venv/bin/python',
);
const children = [];
const tunnelProvider = process.argv.includes('--ngrok') ? 'ngrok' : 'expo';
const tunnel = process.argv.includes('--tunnel') || process.argv.includes('--ngrok');
const native = process.argv.includes('--go') || tunnel;
const addresses = Object.entries(os.networkInterfaces()).flatMap(([name, entries]) =>
  (entries ?? [])
    .filter((entry) => entry.family === 'IPv4' && !entry.internal)
    .map((entry) => ({ name, address: entry.address })),
);
const lan =
  process.env.BLUESTEPS_DEV_HOST ??
  addresses.find((entry) => /wi-fi|wifi|wlan|en0|ethernet|eth0/i.test(entry.name))?.address ??
  addresses.find((entry) => !/virtual|vethernet|vmware|docker|vpn|wsl/i.test(entry.name))?.address;
const apiUrl = native && !tunnel ? `http://${lan}:8000` : 'http://127.0.0.1:8000';
let stopping = false;

function stop(code = 0) {
  if (stopping) return;
  stopping = true;
  for (const child of children) {
    if (!child.pid || child.exitCode !== null) continue;
    if (process.platform === 'win32') {
      spawnSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], {
        stdio: 'ignore',
        windowsHide: true,
      });
    } else child.kill('SIGTERM');
  }
  process.exit(code);
}
process.on('SIGINT', () => stop());
process.on('SIGTERM', () => stop());

function start(command, args, cwd, env = process.env) {
  const child = spawn(command, args, { cwd, env, stdio: 'inherit', windowsHide: true });
  children.push(child);
  child.on('error', (error) => {
    console.error(error.message);
    stop(1);
  });
  child.on('exit', (code) => {
    if (!stopping) stop(code ?? 1);
  });
  return child;
}

async function canReuseTunnelForWeb() {
  const webUrl = 'http://localhost:8081';
  try {
    const manifest = await fetch(webUrl, {
      headers: { 'expo-platform': 'ios', accept: 'application/expo+json' },
      redirect: 'error',
      signal: AbortSignal.timeout(5000),
    });
    if (!manifest.ok) {
      await manifest.body?.cancel();
      return false;
    }
    const { extra } = await manifest.json();
    const config = extra?.expoClient;
    const projectDirectory = config?._internal?.projectRoot;
    if (
      config?.extra?.devApiProxy !== true ||
      typeof projectDirectory !== 'string' ||
      path.relative(expoDirectory, projectDirectory) !== '' ||
      !(await apiReady())
    ) {
      return false;
    }

    // The connected tunnel runs the same loopback API that the local web client uses.
    const web = await fetch(webUrl, {
      headers: { accept: 'text/html' },
      redirect: 'error',
      signal: AbortSignal.timeout(5000),
    });
    await web.body?.cancel();
    return web.ok && web.headers.get('content-type')?.startsWith('text/html');
  } catch {
    return false;
  }
}

function printTunnelQr(origin) {
  const expoUrl = origin.replace(/^https:/, 'exps:');
  console.log(`Quét mã QR bằng Camera trên iPhone hoặc Expo Go trên Android.\n${expoUrl}`);
  const render = String.raw`
import sys
import segno

qr = segno.make_qr(sys.argv[1], error='m')
# The compact renderer uses spaces for dark modules and blocks for light modules.
sys.stdout.write('\x1b[97;40m')
qr.terminal(out=sys.stdout, compact=True)
sys.stdout.write('\x1b[0m')
`;
  const result = spawnSync(python, ['-X', 'utf8', '-c', render, expoUrl], {
    cwd: apiDirectory,
    stdio: 'inherit',
    windowsHide: true,
  });
  if (result.status !== 0) console.warn('Không in được mã QR. Mở địa chỉ Expo Go ở trên.');
}

async function main() {
  if (native && !tunnel && (!lan || !isIPv4(lan))) {
    throw new Error('Không tìm thấy IPv4 LAN. Kết nối Wi-Fi hoặc đặt BLUESTEPS_DEV_HOST.');
  }
  if (!fs.existsSync(python) || !fs.existsSync(path.join(apiDirectory, '.env'))) {
    throw new Error('Thiếu môi trường backend. Xem apps/api/README.md để tạo .venv và .env.');
  }
  const expoHosts = [...new Set(['127.0.0.1', lan].filter(Boolean))];
  const active = await Promise.all(
    expoHosts.map((host) =>
      fetch(`http://${host}:8081/status`, { signal: AbortSignal.timeout(1500) }).then(
        () => true,
        () => false,
      ),
    ),
  );
  if (active.some(Boolean)) {
    if (!native && !process.argv.includes('--clear') && (await canReuseTunnelForWeb())) {
      console.log('Bản web đã sẵn sàng tại http://localhost:8081. Phiên Expo Go tiếp tục chạy.');
      const origin = await waitExpoTunnel(undefined, { timeoutMs: 5000 }).catch(() => null);
      if (origin) printTunnelQr(origin);
      else console.warn('Chưa lấy được địa chỉ HTTPS hiện tại của Expo Go.');
      return;
    }
    throw new Error(
      'Expo cổng 8081 đang chạy. Dùng QR hiện có hoặc dừng phiên cũ bằng Ctrl+C trước khi chạy lại.',
    );
  }
  await new Promise((resolve, reject) => {
    const probe = createServer();
    probe.once('error', () =>
      reject(
        new Error(
          'Cổng Expo 8081 đang được sử dụng. Dừng phiên BlueSteps cũ bằng Ctrl+C trước khi chạy lại.',
        ),
      ),
    );
    probe.listen(8081, '0.0.0.0', () => probe.close(resolve));
  });
  if (!(await apiReady())) {
    // Start only this workspace's existing portable development cluster, if configured for it.
    const database = spawnSync(
      python,
      [
        '-c',
        `
from pathlib import Path
import subprocess
from sqlalchemy.engine import make_url
from bluesteps_api.config import Settings
settings = Settings()
url = make_url(settings.database_url.get_secret_value())
root = Path.cwd().parents[1]
binary = root / '.backend-tools/package/native/bin/pg_ctl.exe'
data = root / '.backend-tools/pgdata'
if url.host in ('localhost','127.0.0.1') and url.port == 55432 and binary.exists() and data.exists():
    if subprocess.run([str(binary),'-D',str(data),'status'],capture_output=True).returncode != 0:
        subprocess.run([str(binary),'-D',str(data),'-l',str(root / '.backend-tools/postgres.log'),'-o','-h 127.0.0.1 -p 55432','-w','start'],check=True)
`,
      ],
      { cwd: apiDirectory, stdio: 'inherit', windowsHide: true },
    );
    if (database.status !== 0) throw new Error('Kiểm tra cấu hình apps/api/.env và PostgreSQL local.');
    // Use the API pool for the first database connection and retain it for app requests.
    console.log('Đang khởi động API và kiểm tra kết nối PostgreSQL…');
    start(
      python,
      [
        '-m',
        'uvicorn',
        'bluesteps_api.main:app',
        '--host',
        native && !tunnel ? '0.0.0.0' : '127.0.0.1',
        '--port',
        '8000',
        '--reload',
      ],
      apiDirectory,
    );
    let connected = false;
    for (let attempt = 0; attempt < 30; attempt++) {
      if (await apiReady()) {
        connected = true;
        break;
      }
      await new Promise((resolve) => setTimeout(resolve, 500));
    }
    if (!connected) throw new Error('API chưa lắng nghe trên cổng 8000. Kiểm tra log Uvicorn.');
  }
  if (native && !tunnel && !(await apiReady(apiUrl))) {
    throw new Error(
      'API cổng 8000 đang chỉ mở localhost hoặc LAN bị chặn. Dừng phiên pnpm dev:connected cũ rồi chạy lại pnpm go:connected.',
    );
  }
  console.log(`Database → API: kết nối thành công tại ${apiUrl}`);
  // Outbox leases permit multiple workers; this launcher owns and stops only its own worker.
  start(python, ['-m', 'bluesteps_api.worker'], apiDirectory);
  const expo = require.resolve('expo/bin/cli', { paths: [path.join(root, 'apps/mobile')] });
  const expoArgs = [
    expo,
    'start',
    ...(tunnel ? ['--go', '--tunnel', tunnelProvider] : native ? ['--go', '--lan'] : ['--web']),
    ...(process.argv.includes('--clear') ? ['--clear'] : []),
    '--port',
    '8081',
  ];
  const expoEnv = {
    ...process.env,
    EXPO_PUBLIC_API_URL: tunnel ? '' : apiUrl,
    BLUESTEPS_DEV_API_PROXY: tunnel ? '1' : '0',
    REACT_NATIVE_PACKAGER_HOSTNAME: native && !tunnel ? lan : '',
  };
  let expoGeneration = 0;
  const expoProcess = tunnel
    ? startExpoProcess({
        args: expoArgs,
        cwd: expoDirectory,
        env: expoEnv,
        onSpawn: (child) => {
          children.push(child);
          expoGeneration++;
        },
        onExit: (code) => stop(code ?? 1),
        isStopping: () => stopping,
      })
    : null;
  if (!tunnel) start(process.execPath, expoArgs, expoDirectory, expoEnv);
  console.log(
    tunnel
      ? `Expo Go tunnel (${tunnelProvider}): dùng URL/QR mới do Expo in bên dưới. Bundle và API dùng chung tunnel; iPhone cần đăng nhập cùng tài khoản Expo với CLI.`
      : native
        ? `Expo Go: exp://${lan}:8081 — Kết nối điện thoại cùng Wi-Fi.\nAPI điện thoại: ${apiUrl}/health/ready\nKiểm tra LAN trên điện thoại: http://${lan}:8081/status — cần hiện packager-status:running. Nếu không tải được, dừng phiên này rồi chạy pnpm go:tunnel:connected.`
        : 'Frontend development: http://localhost:8081 — Ctrl+C để dừng các process của lệnh này.',
  );
  if (native && !tunnel) {
    console.log('Đang chuẩn bị bundle Android/iOS; chờ thông báo sẵn sàng rồi mở Expo Go.');
    await warmExpoBundles();
    console.log(`Expo Go LAN ${lan}:8081 và bundle Android/iOS đã sẵn sàng.`);
    console.log(`Mở bằng trình duyệt điện thoại cùng Wi-Fi: http://${lan}:8081/__bluesteps_go`);
  }
  if (tunnel) {
    console.log(
      'Đang chờ tunnel rồi chuẩn bị bundle Android/iOS; chờ thông báo sẵn sàng rồi quét QR.',
    );
    const prepare = async () => {
      // The supervisor allows one restart. Only the current child's tunnel and
      // both of its bundles can satisfy readiness, even if a retry changes URL.
      for (let attempt = 0; attempt < 2; attempt++) {
        const generation = expoGeneration;
        try {
          await waitExpoTunnel();
          await warmExpoBundles();
          const origin = await waitExpoTunnel();
          if (generation === expoGeneration) return origin;
        } catch (error) {
          if (generation === expoGeneration) throw error;
        }
      }
      throw new Error('Expo đã đổi phiên trong lúc chuẩn bị. Vui lòng chạy lại launcher.');
    };
    const origin = await Promise.race([prepare(), expoProcess.startupFailure]);
    expoProcess.markReady();
    console.log(`Tunnel ${origin} và bundle Android/iOS đã sẵn sàng. Quét QR mới bằng Expo Go.`);
    printTunnelQr(origin);
  }
}
main().catch((error) => {
  console.error(error.message);
  stop(1);
});
