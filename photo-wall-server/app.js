const express = require('express');
const cors = require('cors');
require('dotenv').config();
const session = require('express-session'); // 引入session模块
const { interceptRequest, requireAdmin } = require('./middleware/interceptor');

// 路由导入
const indexRoutes = require('./routes/index');
const adminRoutes = require('./routes/admin');

const app = express();


// 中间件 - 先配置session（必须在路由和拦截器之前）
//
// 没有 SESSION_SECRET 时不再回退到「123456」（等于公开密钥，任何拿到代码的人都能伪造 session）：
// 改成每次启动随机生成一枚临时密钥。照片墙的登录态走 JWT，session 只作兜底，
// 所以重启导致 session 失效是可以接受的；反过来，用默认密钥才是真问题（L-07）。
const sessionSecret = process.env.SESSION_SECRET || (() => {
  console.warn('未配置 SESSION_SECRET，本次启动使用随机临时密钥（重启即失效）。建议在 .env 里配置。');
  return require('crypto').randomBytes(32).toString('base64');
})();

app.use(session({
  secret: sessionSecret,
  resave: false, // 即使session未修改也强制保存（建议false）
  saveUninitialized: false, // 不保存未初始化的session（符合隐私政策）
  cookie: {
    secure: process.env.NODE_ENV === 'production', // 生产环境启用（需HTTPS）
    maxAge: 24 * 60 * 60 * 1000, // session有效期（24小时，可选）
    httpOnly: true, // 防止客户端JS访问cookie（安全措施）
    sameSite: 'lax' // 防止CSRF攻击（可选）
  }
}));

// CORS配置：只允许站点自身（Atlas 由 nginx 以 /atlas 托管在 hanphone.cn 下）
const allowedOrigins = (process.env.CORS_ORIGINS || 'https://hanphone.cn,https://www.hanphone.cn')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

app.use(cors({
  origin(origin, callback) {
    // 同源请求 / 服务端调用没有 Origin 头
    if (!origin || allowedOrigins.includes(origin)) {
      return callback(null, true);
    }
    return callback(null, false);
  },
  methods: ['POST', 'GET', 'OPTIONS'],
  allowedHeaders: ['Content-Type', 'Authorization', 'Token'],
  credentials: true
}));

app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// 处理预检请求
app.options('/', (req, res) => {
  res.status(200).end();
});

// 拦截器应用
app.use(interceptRequest);

// 路由
app.use('/', indexRoutes);
// 管理员鉴权挂在 router 上：只要进得来就必须过 requireAdmin，不再靠路径字符串判断
app.use('/admin', requireAdmin, adminRoutes);

// 404 处理
app.use((req, res) => {
  res.status(404).json({ message: '请求的资源不存在' });
});

// 错误处理
app.use((err, req, res, next) => {
  console.error(err.stack);
  res.status(500).json({ message: '服务器内部错误' });
});

// 启动服务器
//
// 不能用 `require.main === module` 判断：pm2 fork 模式是通过
// ProcessContainerFork.js 加载本文件的，require.main 不是 app.js，
// 那样写会让 pm2 下的进程“在线但不监听端口”（表现为整站 502）。
// 测试里用 NODE_ENV=test 关掉监听，自己 app.listen(0)。
if (process.env.NODE_ENV !== 'test') {
  const PORT = process.env.PORT || 4001;
  app.listen(PORT, () => {
    console.log(`服务器运行在 localhost:${PORT}`);
  });
}

module.exports = app;
