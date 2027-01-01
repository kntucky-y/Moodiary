// Runs without a database: the calls a route reaches are mocked.
process.env.JWT_SECRET = 'test-only';

const assert = require('node:assert/strict');
const { after, before, beforeEach, mock, test } = require('node:test');
const express = require('express');
const jwt = require('jsonwebtoken');

const FriendRequest = require('../models/FriendRequest');
const Friendship = require('../models/Friendship');
const MoodLog = require('../models/Mood');
const NotificationHistory = require('../models/NotificationHistory');
const User = require('../models/User');

const me = '507f1f77bcf86cd799439011';
const other = '507f1f77bcf86cd799439012';
const requestId = '507f1f77bcf86cd799439013';
const friendshipId = '507f1f77bcf86cd799439014';

let server;
let baseUrl;
let saved;
let othersSettings;
let newsRead;

const lean = (value) => ({ lean: async () => value, populate: () => lean(value) });

before(async () => {
  const members = [{ _id: me, name: 'Mika' }, { _id: other, name: 'Ana' }];
  mock.method(User, 'findById', (id) => Object.assign(
    Promise.resolve({ _id: id, tokenVersion: 0 }),
    lean({ _id: id, name: id === me ? 'Mika' : 'Ana' }),
  ));
  mock.method(User, 'find', () => lean([{ _id: other, ...othersSettings }]));
  mock.method(User, 'exists', async () => null);
  mock.method(Friendship, 'updateMany', async () => ({}));
  mock.method(Friendship, 'findOne', async () => null);
  mock.method(Friendship, 'create', async () => ({ _id: friendshipId }));
  mock.method(Friendship, 'findById', () => lean({ _id: friendshipId, members }));
  mock.method(FriendRequest, 'deleteMany', async () => ({}));
  mock.method(FriendRequest, 'findById', async () => ({
    requester: other, recipient: me, status: 'pending', save: async () => {}, deleteOne: async () => {},
  }));
  mock.method(FriendRequest, 'findOne', () => Object.assign(
    Promise.resolve(null),
    { populate: async () => null },
  ));
  mock.method(FriendRequest, 'create', async () => ({
    populate: async () => {},
    toObject: () => ({ _id: requestId, recipient: members[1], createdAt: new Date() }),
  }));
  const noMood = { sort: () => noMood, select: () => noMood, lean: async () => null };
  mock.method(MoodLog, 'findOne', () => noMood);
  mock.method(NotificationHistory, 'updateMany', async (filter) => { newsRead.push(filter); });
  mock.method(NotificationHistory, 'insertMany', async (docs) => { saved.push(...docs); });

  const app = express();
  app.use(express.json());
  app.use('/api/friends', require('../routes/friends'));
  app.use('/api/notifications', require('../routes/notifications'));
  server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  baseUrl = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());
beforeEach(() => {
  saved = [];
  newsRead = [];
  othersSettings = {};
});

const post = async (path, body = {}) => {
  const res = await fetch(`${baseUrl}${path}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${jwt.sign({ userId: me, tokenVersion: 0 }, process.env.JWT_SECRET)}`,
    },
    body: JSON.stringify(body),
  });
  await new Promise((resolve) => setTimeout(resolve, 20));
  return res;
};

test('a friend request tells the other person', async () => {
  const res = await post('/api/friends/request', { userId: other });
  assert.equal(res.status, 201);
  assert.equal(saved.length, 1);
  assert.equal(saved[0].recipient, other);
  assert.equal(saved[0].type, 'friend_request');
  assert.equal(saved[0].payload.message, 'Mika wants to be your buddy');
});

test('accepting tells the person who asked', async () => {
  const res = await post(`/api/friends/${requestId}/accept`);
  assert.equal(res.status, 200);
  assert.equal(saved[0].type, 'friend_accepted');
  assert.equal(saved[0].recipient, other);
  assert.equal(saved[0].payload.friendshipId, friendshipId);
});

test('answering a request marks its own notification as read', async () => {
  for (const answer of ['accept', 'reject']) {
    newsRead = [];
    assert.equal((await post(`/api/friends/${requestId}/${answer}`)).status, 200);
    assert.deepEqual(newsRead, [{
      recipient: me,
      type: 'friend_request',
      'payload.from.id': other,
      isRead: false,
    }]);
  }
});

test('blocked and muted people never cause a notification', async () => {
  for (const list of ['blockedUsers', 'mutedUsers']) {
    othersSettings = { [list]: [me] };
    assert.equal((await post('/api/friends/request', { userId: other })).status, 201);
    assert.equal((await post(`/api/friends/${requestId}/accept`)).status, 200);
  }
  assert.deepEqual(saved, []);
});

test('opening a chat marks only its own messages as read', async (t) => {
  const update = t.mock.method(NotificationHistory, 'updateMany', async () => ({ modifiedCount: 2 }));
  assert.equal((await post('/api/notifications/read-all', { friendshipId })).status, 200);
  const filter = update.mock.calls[0].arguments[0];
  assert.equal(filter.recipient, me);
  assert.equal(filter.type, 'friend_message');
  assert.equal(filter['payload.friendshipId'], friendshipId);

  for (const bad of [{ $ne: null }, 'nope', null, '']) {
    assert.equal((await post('/api/notifications/read-all', { friendshipId: bad })).status, 400);
  }
  assert.equal(update.mock.callCount(), 1);
});
