//! rust-ref/21-scheduler.rs — 调度器试金石的 Rust 参照实现（GS1 #21）。
//!
//! 对照档案：`dossiers/scheduler/accept.ls`（SD9，单线程协作式
//! round-robin：任务表剩余量子＋就绪环＋主循环派发）。
//! 本参照与 L-Sys 档案**逻辑等价**（人审对照），不设机器等价断言。
//!
//! unsafe 审计锚点对应（L-Sys 审计原语 → Rust 侧）：
//! - L-Sys 试点为**零 unsafe 原语**（任务表＋就绪环＋派发链全安全
//!   子集）——Rust 侧同样全程安全（普通 Vec/BTreeMap 承载），
//!   unsafe-surface 种类数 0 = 与安全 Rust 同级（sd4/sd5/sd6/sd7 同款）。

/// 调度器（与 L-Sys `Scheduler` 一比一：任务剩余量子＋就绪环）。
pub struct Scheduler {
    ready: Vec<u64>,
    head: usize,
    #[allow(dead_code)]
    tail: usize,
    t1: u64,
    t2: u64,
    t3: u64,
    done: std::sync::atomic::AtomicU64,
}

impl Scheduler {
    pub fn new() -> Self {
        Scheduler {
            ready: Vec::new(),
            head: 0,
            tail: 0,
            t1: 3,
            t2: 3,
            t3: 3,
            done: std::sync::atomic::AtomicU64::new(0),
        }
    }

    /// seed 就绪队列（对应 L-Sys `s.ready[0]=0; s.ready[1]=1; s.ready[2]=2;`）。
    pub fn seed(&mut self) {
        self.ready.extend([0, 1, 2]);
    }

    /// 跑一个量子（对应 L-Sys `quantum(s, id)`：递减剩余、累加 done、
    /// 未完则回队）。
    pub fn quantum(&mut self, id: u64) {
        match id {
            0 => {
                self.t1 -= 1;
                self.done.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                if self.t1 > 0 {
                    self.ready.push(0);
                }
            }
            1 => {
                self.t2 -= 1;
                self.done.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                if self.t2 > 0 {
                    self.ready.push(1);
                }
            }
            _ => {
                self.t3 -= 1;
                self.done.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
                if self.t3 > 0 {
                    self.ready.push(2);
                }
            }
        }
    }

    /// 主循环（对应 L-Sys `while (done < 9) { 出队 → 派发 }`）。
    /// 返回 done（== 9：三个任务各 3 个量子全部跑完）。
    pub fn run(&mut self) -> u64 {
        self.seed();
        while self.done.load(std::sync::atomic::Ordering::SeqCst) < 9 {
            let id = self.ready[self.head];
            self.head += 1;
            self.quantum(id);
        }
        self.done.load(std::sync::atomic::Ordering::SeqCst)
    }
}

fn main() {
    // mirrors c-ref/scheduler.c's main: the pilot run (assert done == 9),
    // then 100 equal-work groups of the same schedule. Exit codes:
    // 2=deadlock, 3=done!=9, 4=group deadlock, 9=all groups done (the
    // task-completion code the c-ref and the L-Sys dossier both carry).
    let mut s = Scheduler::new();
    s.seed();
    while s.done.load(std::sync::atomic::Ordering::SeqCst) < 9 {
        if s.head >= s.ready.len() {
            std::process::exit(2);
        }
        let id = s.ready[s.head];
        s.head += 1;
        s.quantum(id);
    }
    if s.done.load(std::sync::atomic::Ordering::SeqCst) != 9 {
        std::process::exit(3);
    }
    for _ in 0..100 {
        let mut s2 = Scheduler::new();
        s2.seed();
        while s2.done.load(std::sync::atomic::Ordering::SeqCst) < 9 {
            if s2.head >= s2.ready.len() {
                std::process::exit(4);
            }
            let id = s2.ready[s2.head];
            s2.head += 1;
            s2.quantum(id);
        }
    }
    std::process::exit(9);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn round_robin_completes_all_quanta() {
        let mut s = Scheduler::new();
        let done = s.run();
        assert_eq!(done, 9);
        assert_eq!((s.t1, s.t2, s.t3), (0, 0, 0));
    }
}
