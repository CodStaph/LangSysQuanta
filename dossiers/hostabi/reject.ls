// Dossier P-A / reject — 试点负例：调用点绑定失配（参数类型不符）。
// Target: 07 §3.1 P-A 检查器面（extern 绑定 AI 可验证，07 §3.6）；
// SD3（08 §1）——E-LS-ABI 绑定校验站点。
// Status: checker REJECT（E-LS-ABI）；解释器运行期绑定镜像亦 trap
// （差分 both-reject agree 面）。

extern "host" fn host_add(a: Int, b: Int) -> Int;

fn main() -> Int {
    host_add(1, "two")
}
