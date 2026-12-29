# Plan de Validación de MacPulse

Este documento recoge las comprobaciones automáticas y manuales para asegurarnos de que MacPulse mide bien, consume muy poco y **nunca** recomienda ni permite cerrar procesos esenciales de macOS.

## 1. Pruebas automáticas (`swift test`)

Incluidas en `Tests/MacPulseCoreTests/MacPulseCoreTests.swift`:

| Grupo | Qué valida |
| --- | --- |
| **AppGrouperTests** | Agrupación de subprocesos (p. ej. `Google Chrome Helper (Renderer)` + `GPU`) bajo *Google Chrome* sumando RAM y CPU; agrupación por proceso padre (PPID); traducción a etiquetas en español; protección de `Finder`, `WindowServer`, `kernel_task` y MacPulse; detección de `Guardar antes` en editores/IDEs. |
| **HealthAnalyzerTests** | Puntuación alta (`Óptimo`) en sistema relajado; detección de cuello de botella por presión de memoria / Swap; nunca sugerir cerrar procesos protegidos; alerta de CPU alta; alerta térmica; alerta de batería baja; sensibilidad a límites personalizados. |
| **HistoryBufferTests** | Límite máximo del buffer circular, orden cronológico, filtrado por ventana de tiempo (`1M`, `5M`, `15M`, `30M`) y cálculo de variación (`delta`). |
| **AppActionControllerTests** | Bloqueo estricto al intentar cerrar apps protegidas o el propio PID de MacPulse; cierre limpio de apps normales usando un doble de prueba (`MockTerminator`). |
| **LiveCollectorSmokeTests** | Lectura real de RAM, CPU, disco y procesos del Mac actual; comprobación de que el muestreo es rápido (< 500 ms). |

## 2. Comprobaciones de compilación y ejecución CLI

```bash
# 1. Tests unitarios y smoke tests en vivo
swift test

# 2. Compilación optimizada en release
swift build -c release

# 3. Autodiagnóstico real en consola (incluye consumo propio)
.build/release/MacPulse --self-check

# 4. Empaquetado y firma ad-hoc de la app nativa
bash scripts/build-app.sh
codesign --verify --verbose build/MacPulse.app
```

## 3. Lista de verificación manual en la app real

1. **Estética y claridad visual**: abre `build/MacPulse.app` y comprueba que se ve nítida en modo oscuro, con el gráfico de área, las pastillas superiores `RAM` / `CPU`, la cuadrícula 2×3, el medidor semicircular y la tabla desplegable.
2. **Despliegue de tareas por app**: pulsa sobre *Google Chrome* o *Safari* y comprueba que aparecen sus subprocesos en español (*Pestaña / Contenido web*, *Aceleración gráfica (GPU)*, etc.) ordenados por consumo.
3. **Consumo propio ultraligero**: comprueba la barra inferior (`Consumo propio de MacPulse`) y contrástalo con *Monitor de Actividad*: debe mantenerse alrededor de ~20–50 MB y muy poca CPU.
4. **Modo widget flotante y fijar encima**: pulsa el icono de widget compacto y el pin; cambia de aplicación y comprueba que sigue visible encima en un tamaño pequeño.
5. **Barra de menú**: cierra o minimiza la ventana y confirma que sigue mostrando `CPU XX% · RAM YY%` en la barra superior de macOS y que el popover abre al instante.
6. **Cierre seguro**: prueba cerrar una app de prueba no crítica (p. ej. Calculadora) y comprueba que desaparece de la lista; confirma que *Sistema macOS* y *Finder* muestran candado y no se pueden cerrar.
7. **Límites personalizados**: abre el icono de ajustes, baja temporalmente el límite de RAM por debajo de tu uso actual y confirma que la línea discontinua del gráfico, la alerta y las recomendaciones reaccionan al momento.
