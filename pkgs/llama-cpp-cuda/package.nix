{
  llama-cpp,
  cudaPackages,
  fetchFromGitHub,
}:

# llama.cpp b13046 с CUDA-поддержкой, скомпилированный только для архитектуры
# используемой видеокарты (RTX 4060 Laptop = sm_89).
#
# Почему версия зафиксирована здесь, а не берётся из nixpkgs:
# - ветка nixpkgs-unstable отстала от master — в ней ещё 1.1.0 (build b12774)
#   БЕЗ архитектуры qwen4exp; GGUF-модели Qwen4 (Qwen4-9B-Preview требует
#   b12973+) в ней не загрузятся;
# - home-конфиг потребляет этот форк с follows = stable (26.11), где база ещё
#   старше — llama-cpp 1.0.0.
# Пин на tег делает результат одинаковым при любой базе.
# b13046 (пререлиз 2026-12-07) добавляет архитектуру mellum (Mellum2.1
# 12B-A2.5B от JetBrains) + свежие фиксы; qwen4exp на месте.
# Обновление: обнови tag; для src.hash хвостовой build с lib.fakeHash —
# fetchFromGitHub хеширует РАСПАКОВАННОЕ СОДЕРЖИМОЕ (recursiveHash), а не
# tarball, поэтому хеш из ошибки ("got: ...") и есть правильный. npmDepsHash
# менять, если изменился ui/apps/chat/package-lock.json.
#
# Дефолтная nixpkgs-сборка строит ядра сразу для всех 10 архитектур
# (sm_75 ... sm_121a) — компиляция занимает 3+ часа. Здесь
# cmakeCudaArchitecturesString сужен до одной архитектуры: ~20–40 минут.
#
# Если поменяешь GPU — обнови cmakeCudaArchitecturesString:
#   sm_75 = RTX 20 / T4,   sm_80 = A100,          sm_86 = RTX 30,
#   sm_89 = RTX 4060–4090, sm_90 = H100,          sm_120 = RTX 50.
(llama-cpp.override {
  cudaSupport = true;
  cudaPackages = cudaPackages // {
    flags = cudaPackages.flags // {
      cmakeCudaArchitecturesString = "89";
    };
  };
}).overrideAttrs (old: {
  version = "b13046";
  src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "llama.cpp";
    tag = "b13046";
    hash = "sha256-WPPW+4lF7RfmoKMOJi9l3/VHCU9kp3K0tfb2GmDGK0w=";
  };

  # В v1.1.1 веб-UI переехал из tools/ui в ui/apps/chat.
  # Нужно, когда базовый nixpkgs старше (26.11 / unstable — tools/ui).
  # lock-файл UI не менялся с v1.1.1 — npmDepsHash тот же.
  npmRoot = "ui/apps/chat";
  npmDepsHash = "sha256-ogXf1Ay3TnCLbkMcXVHdZhxL3PzJdlMT+RyXpcy/Qrw=";

  # Исходники b13046 по-прежнему подключают <nvml.h> (ggml/src/ggml-cuda/ggml-cuda.cu),
  # а в старом базовом nixpkgs этого заголовка в buildInputs нет
  # (в master его добавили вместе с 1.1.1) — добавляем вручную.
  buildInputs = (old.buildInputs or [ ]) ++ [ cudaPackages.cuda_nvml_dev ];
})
