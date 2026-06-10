# SysMon — Monitor de Recursos do Sistema

> Monitor de recursos em tempo real para **Linux desktop** e **Android**, construído com Flutter e Go.

---

## Sobre este projeto

Este projeto foi desenvolvido com **auxílio de inteligência artificial** (Claude, da Anthropic) como parte de um processo de aprendizado em desenvolvimento de software. A IA foi utilizada para discutir arquitetura, gerar o código base, depurar erros e explicar decisões técnicas ao longo de todo o desenvolvimento. Todo o código foi revisado, executado e validado pelo desenvolvedor em ambiente real.

O objetivo foi construir uma aplicação desktop funcional aplicando conceitos sólidos de engenharia de software — **Clean Architecture**, **SOLID**, separação de responsabilidades e testes automatizados — enquanto se explorava a integração entre duas linguagens distintas (Dart e Go) em uma mesma aplicação.

---

## Funcionalidades

| Métrica | Linux | Android |
|---------|:-----:|:-------:|
| CPU % | ✅ | ✅ |
| RAM % + uso em MB | ✅ | ✅ |
| GPU % | ✅ NVIDIA / AMD | ❌ |
| VRAM % + uso em MB | ✅ NVIDIA / AMD | ❌ |
| Disco — leitura/escrita KB/s | ✅ | ❌ |
| Rede — download/upload KB/s | ✅ | ✅ |
| Temperatura CPU °C | ✅ (hwmon/thermal) | ❌ |

- Histórico dos últimos **60 segundos** por métrica
- Gráfico de linha com área preenchida, atualizado a cada segundo
- Indicador visual de variação (delta) por leitura
- Dot animado sinalizando que o monitor está ativo

---

## Arquitetura geral

A aplicação é dividida em dois processos independentes que se comunicam via HTTP local:

```
┌─────────────────────────────────────────────────────────┐
│                  Flutter app (UI)                        │
│                                                          │
│  Presentation ──► Domain ◄── Data                        │
│  (BLoC)            (entities,    (datasources,           │
│                     usecases,     DTOs,                  │
│                     repository    repository impl)        │
│                     interface)                           │
│                         │                                │
│              HTTP GET localhost:7070                      │
└─────────────────────────┼───────────────────────────────┘
                          │  loopback — nunca sai do kernel
┌─────────────────────────┼───────────────────────────────┐
│              Go subprocess (backend)                     │
│                                                          │
│   cmd/server ──► handler ──► collector ──► /proc         │
│   (entrypoint)   (HTTP)      (interface)   sysfs         │
│                              linux_impl    nvidia-smi    │
└─────────────────────────────────────────────────────────┘
```

### Por que dois processos?

No Linux, ler métricas do sistema exige acesso a arquivos como `/proc/stat`, `/proc/meminfo`, `/proc/diskstats` e `/proc/net/dev`. Fazer isso de forma robusta em Dart puro é trabalhoso e frágil. Go possui o ecossistema e a biblioteca padrão ideais para esse tipo de leitura de sistema — manipulação de arquivos, execução de subcomandos (`nvidia-smi`) e concorrência.

A separação em processos também traz um benefício de estabilidade: se o backend Go travar ou lançar um panic, a UI Flutter continua viva e exibe a mensagem de erro sem derrubar o aplicativo.

---

## Estrutura de diretórios

```
sysmon_app/
│
├── go_server/                          # Backend Go
│   ├── cmd/server/
│   │   └── main.go                    # Entrypoint — HTTP server + graceful shutdown
│   ├── internal/
│   │   ├── collector/
│   │   │   ├── collector.go           # Interface Collector (contrato)
│   │   │   └── linux_collector.go     # Implementação Linux (/proc, sysfs, nvidia-smi)
│   │   ├── handler/
│   │   │   └── metrics_handler.go     # GET /metrics · GET /health
│   │   └── model/
│   │       └── metrics.go             # Tipos de domínio Go (structs com JSON tags)
│   └── test/
│       └── collector_test.go          # Testes de integração do coletor
│
└── lib/                               # Frontend Flutter
    ├── main.dart                      # Composição de dependências (DI manual)
    │
    ├── domain/                        # Camada de domínio — zero dependências externas
    │   ├── entities/
    │   │   └── metrics_snapshot.dart  # Entidade imutável (Equatable)
    │   ├── repositories/
    │   │   └── metrics_repository.dart # Interface do repositório
    │   └── usecases/
    │       └── get_metrics.dart       # Caso de uso: buscar um snapshot
    │
    ├── data/                          # Camada de dados
    │   ├── models/
    │   │   └── metrics_dto.dart       # DTO: JSON ↔ entidade de domínio
    │   ├── datasources/
    │   │   ├── linux_metrics_datasource.dart   # Gerencia subprocess Go
    │   │   └── android_metrics_datasource.dart # Lê /proc diretamente (Android)
    │   └── repositories/
    │       └── metrics_repository_impl.dart    # Seleção de datasource por plataforma
    │
    └── presentation/                  # Camada de apresentação
        ├── bloc/
        │   ├── metrics_bloc.dart      # Orquestra polling e histórico
        │   ├── metrics_event.dart     # Started · Stopped · _Ticked
        │   └── metrics_state.dart     # Initial · Loaded · Error (sealed classes)
        ├── pages/
        │   └── monitor_page.dart      # Página principal com TabBar
        └── widgets/
            ├── resource_card.dart     # Card de recurso com nome, valor, delta e gráfico
            ├── spark_line.dart        # Gráfico CustomPainter — sem dependências externas
            └── live_dot.dart          # Dot animado (FadeTransition)
```

---

## Clean Architecture aplicada

O projeto segue o padrão de **dependência unidirecional** entre camadas:

```
presentation  →  domain  ←  data
```

- **domain** não importa nada de Flutter, de HTTP, nem de Go. É Dart puro. Pode ser testado sem nenhuma dependência de plataforma.
- **data** implementa as interfaces definidas em domain. É o único lugar que sabe que existe uma requisição HTTP, um processo filho ou um arquivo em `/proc`.
- **presentation** (BLoC) depende apenas do caso de uso `GetMetrics`. Não sabe se os dados vêm do Go, do Android ou de um mock de teste.

Essa separação tem um custo real — mais arquivos, mais classes, mais camadas de indireção — que é justificado à medida que o projeto cresce. Para uma aplicação pequena, é um investimento na manutenibilidade futura.

---

## Decisões arquiteturais e trade-offs

### Go como subprocess via HTTP local

**Alternativas avaliadas:**

| Abordagem | Vantagens | Desvantagens |
|-----------|-----------|--------------|
| **HTTP subprocess** *(escolhida)* | Build simples, isolamento de falhas, debug com `curl` | Overhead de ~1ms por poll, porta TCP necessária |
| FFI / CGo | Latência de microssegundos, mesmo processo | Build requer GCC, crash no Go derruba Flutter |
| gRPC | Contrato tipado, streaming nativo | Complexidade excessiva para uso local |
| stdin/stdout (pipes) | Sem porta, latência mínima | Sincronização manual, sem debug externo |

A escolha por HTTP é pragmática: para um poll de 1 segundo, a diferença de latência entre HTTP e pipes é imperceptível para o usuário. O ganho em debuggabilidade (`curl localhost:7070/metrics`) e simplicidade de build (`CGO_ENABLED=0`) justificam a escolha.

### BLoC em vez de Provider ou Riverpod

BLoC força a separação explícita entre **eventos** (intenções) e **estados** (resultados). Isso torna o fluxo de dados previsível e auditável — cada mudança de estado é rastreável a um evento específico. O custo é mais boilerplate. Para este projeto, o benefício é a facilidade de teste com `bloc_test` e a clareza do ciclo de vida do polling.

### `sealed class` para estados

```dart
sealed class MetricsState {}
final class MetricsInitial extends MetricsState {}
final class MetricsLoaded  extends MetricsState {}
final class MetricsError   extends MetricsState {}
```

O compilador Dart exige que todo `switch` sobre uma `sealed class` seja exaustivo. Se um novo estado for adicionado no futuro, todos os pontos de uso quebram em tempo de compilação — não em runtime.

### SparkLine com CustomPainter em vez de biblioteca de gráficos

Bibliotecas como `fl_chart` ou `syncfusion_flutter_charts` adicionam centenas de KB ao bundle e uma camada de abstração desnecessária para um caso de uso simples. O `CustomPainter` oferece controle total sobre cada pixel com zero dependências externas. O custo é implementar a lógica de curva de Bézier e os cálculos de escala manualmente.

### DTO separado da entidade de domínio

```
JSON (Go) → MetricsDto.fromJson() → MetricsSnapshot (entidade)
```

O DTO isola o formato de serialização da lógica de negócio. Se o Go mudar o nome de um campo JSON, apenas o `fromJson` precisa ser atualizado — a entidade de domínio e tudo que a usa permanece intacto.

### Injeção de dependência manual

A composição de dependências acontece em `main.dart` sem nenhum framework de DI:

```dart
final repository = MetricsRepositoryImpl();
final getMetrics  = GetMetrics(repository);
final bloc        = MetricsBloc(getMetrics: getMetrics);
```

Para o tamanho atual do projeto, `get_it` ou `injectable` adicionariam complexidade sem benefício real. A DI manual também torna as dependências explícitas e legíveis.

---

## Como executar

### Pré-requisitos

```bash
# Ubuntu / Debian
sudo apt install clang cmake ninja-build libgtk-3-dev pkg-config golang-go
flutter config --enable-linux-desktop
```

### Compilar e rodar

```bash
# 1. Compilar o servidor Go
cd go_server
go build -o ../assets/metrics_server ./cmd/server/
cd ..

# 2. Instalar dependências Flutter
flutter pub get

# 3. Rodar em modo debug
flutter run -d linux
```

### Makefile (atalho)

```makefile
run:
	cd go_server && go build -o ../assets/metrics_server ./cmd/server/
	flutter run -d linux

build:
	cd go_server && go build -o ../assets/metrics_server ./cmd/server/
	flutter build linux --release
```

### Android

No Android, o Go não é utilizado — o Flutter lê `/proc` diretamente via Dart. Não é necessário compilar o servidor.

```bash
flutter run -d <device-id>
```

---

## Testes

```bash
# Testes Go (requer Linux — lê /proc real)
cd go_server
go test ./test/... -v

# Testes Flutter (unitários, sem dependência de plataforma)
flutter test test/
```

Os testes Flutter cobrem:

- `MetricsBloc` — polling, acumulação de histórico, propagação de erros
- `MetricsDto` — parsing de JSON completo e com campos ausentes, mapeamento para entidade

---

## Leituras recomendadas

Este projeto foi desenvolvido em paralelo ao estudo dos livros:

- **Fundamentos da Arquitetura de Software** — Mark Richards & Neal Ford
- **Arquitetura de Software: As Partes Difíceis** — Neal Ford et al.

Os conceitos de acoplamento, coesão, trade-offs arquiteturais e estilos de arquitetura discutidos nesses livros influenciaram diretamente as decisões documentadas acima.

---

## Licença

MIT