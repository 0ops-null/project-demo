# -*- coding: utf-8 -*-
"""Ступенчатые shape-классы для stress-профиля (ёмкостное тестирование, SLA-4).

Ступени задаются переменной окружения ROBOT_SHOP_STAGES, формат:
  "60u:2m,150u:2m,300u:3m,450u:3m,600u:5m"
(60 пользователей 2 минуты, затем 150 пользователей 2 минуты, ...)
"""
import os


class StressShape:
    """Ступенчатый рост нагрузки с удержанием плато."""

    def __init__(self, environment):
        self.environment = environment
        stages_env = os.environ.get("ROBOT_SHOP_STAGES", "60u:2m,150u:2m,300u:3m")
        self.stages = []
        for part in stages_env.split(","):
            users, dur = part.strip().split(":")
            self.stages.append((int(users.rstrip("u")), _dur_seconds(dur)))
        self.stage_idx = 0
        self.stage_start = 0.0

    def tick(self):
        import time
        if self.stage_idx >= len(self.stages):
            return None
        users, dur = self.stages[self.stage_idx]
        now = time.time()
        if now - self.stage_start >= dur:
            self.stage_idx += 1
            self.stage_start = now
            if self.stage_idx >= len(self.stages):
                return None
            users, _ = self.stages[self.stage_idx]
        return users, users


def _dur_seconds(s):
    s = s.strip().lower()
    if s.endswith("m"):
        return int(s[:-1]) * 60
    if s.endswith("h"):
        return int(s[:-1]) * 3600
    return int(s.rstrip("s"))
