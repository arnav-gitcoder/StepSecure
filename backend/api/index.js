// Entry point on Vercel. vercel.json sends every path here.
import { createApp } from '../src/app.js';
import { connect } from '../src/firebase.js';

export default createApp(connect());
