-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- Requests the URL given to wrk with a query that differs on every request,
-- so that no cache between wrk and the server answers it.  When done,
-- writes a JSON summary to the file named by OUT.

local threads = 0
local n = 0

function setup(thread)
  thread:set("id", threads)
  threads = threads + 1
end

function request()
  n = n + 1
  return wrk.format(nil, wrk.path .. "?b=" .. id .. "-" .. n)
end

function done(summary, latency, requests)
  local out = assert(io.open(os.getenv("OUT"), "w"))
  out:write(string.format(
    '{"requests":%.0f,"duration_us":%.0f,"bytes":%.0f,"connect_errors":%.0f,' ..
    '"read_errors":%.0f,"write_errors":%.0f,"status_errors":%.0f,"timeouts":%.0f,' ..
    '"p50_us":%.0f,"p99_us":%.0f,"max_us":%.0f}\n',
    summary.requests, summary.duration, summary.bytes, summary.errors.connect,
    summary.errors.read, summary.errors.write, summary.errors.status,
    summary.errors.timeout, latency:percentile(50), latency:percentile(99),
    latency.max))
  out:close()
end
