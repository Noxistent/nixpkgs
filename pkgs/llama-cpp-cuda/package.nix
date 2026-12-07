{
  llama-cpp,
  cudaPackages,
}:

# llama.cpp с CUDA-поддержкой, но скомпилированный только для архитектуры
# используемой видеокарты (RTX 4060 Laptop = sm_89).
#
# Версия — из закреплённого nixpkgs (flake.lock этого репо). Держим lock
# свежим (`nix flake update nixpkgs`): нужна версия с поддержкой qwen4exp
# (b12973+), иначе GGUF-модели Qwen4 не загрузятся.
#
# Дефолтная nixpkgs-сборка строит ядра сразу для всех 10 архитектур
# (sm_75 ... sm_121a) — компиляция занимает 3+ часа. Здесь
# cmakeCudaArchitecturesString сужен до одной архитектуры: ~20–40 минут.
#
# Если поменяешь GPU — обнови cmakeCudaArchitecturesString:
#   sm_75 = RTX 20 / T4,   sm_80 = A100,          sm_86 = RTX 30,
#   sm_89 = RTX 4060–4090, sm_90 = H100,          sm_120 = RTX 50.
llama-cpp.override {
  cudaSupport = true;
  cudaPackages = cudaPackages // {
    flags = cudaPackages.flags // {
      cmakeCudaArchitecturesString = "89";
    };
  };
}
