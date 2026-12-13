// PM2 process definition for the MindTwin ML service.
//
//   cd ml_service
//   pm2 start ecosystem.config.js
//   pm2 save
//
// The backend reaches this service at ML_SERVICE_URL (default
// http://127.0.0.1:8000). If it is down the journal endpoints fall back to the
// transcript model's own tone, so voice journals keep working.
module.exports = {
  apps: [
    {
      name: 'mindtwin-ml',
      script: '.venv/Scripts/uvicorn.exe',
      args: 'main:app --host 127.0.0.1 --port 8000',
      cwd: __dirname,
      interpreter: 'none',
      autorestart: true,
      max_restarts: 20,
      max_memory_restart: '600M',
      env: {
        PYTHONIOENCODING: 'utf-8',
      },
    },
  ],
};
