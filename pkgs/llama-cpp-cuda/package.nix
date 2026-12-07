{
  llama-cpp,
  cudaPackages,
  fetchFromGitHub,
}:

# llama.cpp v1.1.1 с CUDA-поддержкой, скомпилированный только для архитектуры
# используемой видеокарты (RTX 4060 Laptop = sm_89).
#
# Почему версия зафиксирована здесь, а не берётся из nixpkgs:
# - ветка nixpkgs-unstable отстала от master — в ней ещё 1.1.0 (build b12774)
#   БЕЗ архитектуры qwen4exp; GGUF-модели Qwen4 (Qwen4-9B-Preview требует
#   b12973+) в ней не загрузятся;
# - home-конфиг потребляет этот форк с follows = stable (26.11), где база ещё
#   старше — llama-cpp 1.0.0.
# Пин на v1.1.1 (b12977, qwen4exp есть) делает результат одинаковым при любой
# базе. Когда выйдут 1.1.2+ — обнови version, src.hash и npmDepsHash.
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
  version = "1.1.1";
  src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "llama.cpp";
    tag = "v1.1.1";
    hash = "sha256-TbaztJwADE4M3BsdAQ/tz44UuzHWDRU6uWZWInzjgLw=";
  };

  # В v1.1.1 веб-UI переехал из tools/ui в ui/apps/chat.
  # Нужно, когда базовый nixpkgs старше (26.11 / unstable — tools/ui).
  npmRoot = "ui/apps/chat";
  npmDepsHash = "sha256-ogXf1Ay3TnCLbkMcXVHdZhxL3PzJdlMT+RyXpcy/Qrw=";

  # Исходники v1.1.1 подключают <nvml.h> (ggml/src/ggml-cuda/ggml-cuda.cu),
  # а в старом базовом nixpkgs этого заголовка в buildInputs нет
  # (в master его добавили вместе с 1.1.1) — добавляем вручную.
  buildInputs = (old.buildInputs or [ ]) ++ [ cudaPackages.cuda_nvml_dev ];
})
