-- SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
--
-- SPDX-License-Identifier: 0BSD OR CC0-1.0

-- executeFile with a search of PATH and an environment of its own, which goes
-- through base's execvpe
import System.Posix.Process (executeFile)

main :: IO ()
main = executeFile "sh" True ["-c", "echo exec-env $X"] (Just [("X", "ok")])
