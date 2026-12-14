-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- With PATHS set to a file of paths, one per line, each thread requests them
-- in turn from its own offset; otherwise every request asks for the URL
-- given to wrk.  When done, writes a JSON summary to the file named by OUT.

local paths = {}
local next_path = 0
local threads = 0

function setup(thread)
  thread:set("id", threads)
  threads = threads + 1
end

if os.getenv("PATHS") then
  function init(args)
    for line in io.lines(os.getenv("PATHS")) do
      paths[#paths + 1] = line
    end
    next_path = (id * 7919) % #paths
  end

  function request()
    next_path = next_path % #paths + 1
    return wrk.format(nil, paths[next_path])
  end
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
