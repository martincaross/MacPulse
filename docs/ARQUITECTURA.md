# Arquitectura de MacPulse (Guía sencilla)

Esta guía explica **cómo está pensada y organizada** una aplicación nativa de monitoreo de rendimiento en macOS, para que entiendas cada pieza y puedas seguir mejorándola.

## 1. ¿Por qué una app nativa (Swift + SwiftUI) en vez de una web?

| Aspecto | App web / Electron | App nativa (Swift + SwiftUI) |
| --- | --- | --- |
| **Consumo de RAM** | ~150 – 450 MB solo para arrancar (lleva un navegador dentro) | ~20 – 45 MB |
| **Consumo de CPU** | Alto al actualizar gráficos cada pocos segundos | Muy bajo (< 1 % en reposo) |
| **Acceso al sistema** | Imposible desde el navegador; necesita un servidor intermedio | Directo a las APIs de macOS (`Darwin`, `IOKit`, `AppKit`) |
| **Widget flotante y barra de menú** | Limitado o inexistente | Nativo (`MenuBarExtra` + ventana flotante `.floating`) |

En resumen: **un monitor no debe convertirse en la app que más consume en tu Mac**.

---

## 2. Cómo funcionan las métricas en macOS (lo que realmente importa)

- **RAM usada vs. Presión de memoria vs. Swap**
  - En macOS es normal ver la RAM bastante llena: el sistema aprovecha la memoria libre como caché para ir más rápido.
  - La **Presión de memoria** (`Normal`, `Atención`, `Crítica`) indica si macOS está empezando a pasar apuros de verdad.
  - El **Swap** ocurre cuando la RAM se queda corta y macOS usa el disco SSD como memoria temporal. Un poco es normal; varios GB activos sí suelen causar tirones.
- **CPU normalizada (0–100 %)**
  - En monitores clásicos, un proceso que usa 4 núcleos aparece como `400%`. En MacPulse lo **normalizamos** entre el número total de núcleos para que siempre sea un porcentaje fácil de entender (`0%` a `100%` del total de tu Mac).
- **Por qué una app tiene varias "tareas" (Helpers)**
  - Los navegadores y apps modernas (Chrome, Safari, VS Code, Slack, etc.) crean subprocesos para aislar cada pestaña, la gráfica (GPU), extensiones y red.
  - MacPulse los **agrupa todos bajo el nombre propio de la app** (por ejemplo *Google Chrome*), suma su RAM y CPU real, y si despliegas la fila traduce cada subproceso a español cotidiano (*Pestaña / Contenido web*, *Aceleración gráfica (GPU)*, *Extensión / Plugin*).
- **Estado térmico**
  - Cuando el Mac se calienta demasiado (`Caliente` / `Crítico`), macOS frena el procesador automáticamente para protegerse (*thermal throttling*). Eso se nota como lentitud repentina.

---

## 3. Estructura de carpetas del proyecto

Separamos el **cerebro** (`MacPulseCore`, lógica pura y sensores) de la **pantalla** (`MacPulseApp`, interfaz SwiftUI):

```text
monitor_mac/
├── Package.swift
├── docs/
│   ├── ARQUITECTURA.md                     # Esta guía
│   └── PLAN_VALIDACION.md                  # Plan de pruebas y validación
├── scripts/
│   └── build-app.sh                        # Empaqueta build/MacPulse.app
├── Sources/
│   ├── MacPulseCore/                       # Cerebro (sin UI, 100% testeable)
│   │   ├── Models/SystemModels.swift       # Tipos de datos compartidos
│   │   ├── Collectors/
│   │   │   ├── SystemMetricsCollector.swift # CPU, RAM, Swap, Disco, Batería, Calor
│   │   │   └── ProcessCollector.swift       # Lista de procesos sin lanzar comandos
│   │   ├── Analysis/
│   │   │   ├── AppGrouper.swift            # Agrupa por nombre real + seguridad
│   │   │   ├── HealthAnalyzer.swift        # Puntuación 0-100 y recomendaciones
│   │   │   └── HistoryBuffer.swift         # Historial acotado para los gráficos
│   │   └── Actions/
│   │       └── AppActionController.swift   # Cierre seguro (bloquea apps del sistema)
│   └── MacPulseApp/                        # Interfaz SwiftUI (estética oscura)
│       ├── Theme/PulseTheme.swift          # Paleta y tarjetas inspiradas en la ref.
│       ├── State/MonitorViewModel.swift    # Estado reactivo, loop adaptativo e iconos
│       ├── Views/
│       │   ├── DashboardView.swift         # Panel completo + barra superior
│       │   ├── LiveMetricChartView.swift   # Gráfico de área con crosshair y límites
│       │   ├── PerformanceGridView.swift   # Tarjetas KPI 2x3 interactivas
│       │   ├── HealthGaugeView.swift       # Medidor semicircular de salud
│       │   ├── AppScreenerView.swift       # Tabla de apps desplegable
│       │   ├── RecommendationsView.swift   # Avisos accionables en 1 clic
│       │   ├── CompactWidgetView.swift     # Modo widget flotante compacto
│       │   ├── MenuBarPopoverView.swift    # Resumen en la barra de menú
│       │   └── ThresholdsSettingsView.swift # Configuración de límites
│       └── MacPulseApp.swift               # Punto de entrada y modo --self-check
└── Tests/
    └── MacPulseCoreTests/
        └── MacPulseCoreTests.swift         # Tests unitarios y smoke tests reales
```

## 4. Seguridad al cerrar aplicaciones

MacPulse clasifica cada aplicación en tres niveles:

1. **Cerrable (verde)**: apps de uso normal (navegadores, mensajería, música, etc.). El botón pide un cierre limpio (`terminate`).
2. **Guardar antes (ámbar)**: editores, IDEs y apps creativas (Xcode, VS Code, Pages, Figma, etc.). Siempre pide confirmación antes de cerrar.
3. **Protegida (gris / candado)**: Finder, Dock, `WindowServer`, `kernel_task`, `Sistema macOS` y el propio MacPulse. **Nunca** se recomiendan para cerrar y están bloqueadas en código.

## 5. Referencia visual

La estética oscura (fondo obsidiana `#0B0D11`, tarjetas `#12151C`, bordes sutiles, gráfico de área con degradado + pastilla en el eje derecho, cuadrícula de rendimiento 2×3 y medidor semicircular) busca una interfaz limpia de telemetría en tiempo real.
