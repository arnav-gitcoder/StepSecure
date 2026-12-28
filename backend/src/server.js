// Runs the service as a normal web server: on your computer, or on any host
// that keeps a Node process running.
import { createServer } from 'node:http';
import { createApp } from './app.js';
import { connect } from './firebase.js';

const port = Number(process.env.PORT ?? 8790);
createServer(createApp(connect())).listen(port, () => {
  console.log(`StepSecure service on port ${port}`);
});
