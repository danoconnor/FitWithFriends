'use strict';
import debug from 'debug';
import express from 'express';
import path from 'path';
import favicon from 'serve-favicon';
import logger from 'morgan';
import cookieParser from 'cookie-parser';
import bodyParser from 'body-parser';

import routes from './routes/index';
import users from './routes/users';
import oauth from './routes/auth';
import competitions from './routes/competitions';
import activityData from './routes/activityData';
import admin from './routes/admin';
import testHelpers from './routes/testHelpers';
import pushNotifications from './routes/pushNotifications';
import subscriptions from './routes/subscriptions';
import appStoreNotifications from './routes/appStoreNotifications';
import wellKnown from './routes/wellKnown';
import appMetadata from './routes/appMetadata';
import HttpError from './utilities/httpError';
import { authenticateAdmin } from './utilities/adminAuthenticator';
import { lowercaseQueryParser } from './utilities/queryParser';

import oauthServer from './oauth/server';

var app = express();

// view engine setup
app.set('views', path.join(__dirname, '../views'));
app.set('view engine', 'pug');

// Lowercase all query params so we don't need to worry about casing. This has to
// live in the query parser: Express 5 re-parses req.query on every access, so a
// middleware that edits req.query has no effect.
app.set('query parser', lowercaseQueryParser);

// uncomment after placing your favicon in /public
//app.use(favicon(__dirname + '/public/favicon.ico'));
app.use(logger('dev'));
app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: false }));
app.use(cookieParser());
app.use(express.static(path.join(__dirname, '../public')));


app.use('/', routes);
app.use('/oauth', oauth);
app.use('/users', users);
app.use('/competitions', oauthServer.authenticate(), competitions);
app.use('/activityData', oauthServer.authenticate(), activityData);
app.use('/pushNotifications', oauthServer.authenticate(), pushNotifications);
app.use('/subscriptions', oauthServer.authenticate(), subscriptions);
app.use('/appstore', appStoreNotifications);
app.use('/admin', authenticateAdmin, admin);
app.use('/testHelpers', testHelpers);
app.use('/.well-known', wellKnown);
app.use('/appMetadata', appMetadata);

// catch 404 and forward to error handler
app.use(function (req, res, next) {
    const err = new HttpError(404, 'Not Found');
    next(err);
});

// error handlers
 app.use(function (err, _req, res, next) {
    const status = err.statusCode || 500;
    res.status(status);
    console.error(err.message);

    // Only show the stack trace (which includes server file paths) when running locally or in tests
    const showStackTrace = process.env.NODE_ENV === 'test' || process.env.NODE_ENV === 'development';

    res.render('error', {
        message: err.message,
        status: status,
        stack: showStackTrace ? err.stack : null
    });
 });

app.set('port', process.env.PORT || 3000);

const server = app.listen(app.get('port'), function () {
    const address = server.address();
    if (address != null && typeof address !== 'string') {
        console.log('Express server listening on port ' + address.port);
    } else {
        console.log('Express server listening on port ' + app.get('port'));
    }
});

