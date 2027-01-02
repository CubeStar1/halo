CREATE TABLE IF NOT EXISTS chats (
  id      TEXT PRIMARY KEY,
  title   TEXT NOT NULL,
  updated REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS chats_updated ON chats (updated);

-- pos counts from 1: questions are odd, answers even, so turn n is pos 2n-1 and 2n.
CREATE TABLE IF NOT EXISTS messages (
  chat_id  TEXT NOT NULL REFERENCES chats (id),
  pos      INTEGER NOT NULL,
  role     TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
  content  TEXT NOT NULL,
  question TEXT, -- user messages only: the tidied question, shown on the watch
  PRIMARY KEY (chat_id, pos)
);

-- Questions the model suggested after a turn, as a JSON list. Older turns have none.
CREATE TABLE IF NOT EXISTS suggestions (
  chat_id TEXT NOT NULL REFERENCES chats (id),
  turn    INTEGER NOT NULL,
  items   TEXT NOT NULL,
  PRIMARY KEY (chat_id, turn)
);

-- One row per request from the watch. The id is the watch's own request id.
CREATE TABLE IF NOT EXISTS jobs (
  id      TEXT PRIMARY KEY,
  state   TEXT NOT NULL CHECK (state IN ('running', 'done', 'failed')),
  started REAL NOT NULL,
  chat_id TEXT,
  turn    INTEGER,
  status  INTEGER, -- the HTTP status, error code and message of a failure
  code    TEXT,
  message TEXT
);
CREATE INDEX IF NOT EXISTS jobs_started ON jobs (started);
