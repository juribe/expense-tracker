# Meta Pixel y medición de conversiones

Yogasto usa Meta Pixel para medir el recorrido de adquisición:

```text
PageView → CompleteRegistration → FirstExpense → (Purchase)
```

La prioridad de las campañas es **CompleteRegistration**, seguida de
**FirstExpense** para distinguir registros reales de usuarios que empiezan a
usar la aplicación.

## 1. Crear el Pixel en Meta Events Manager

1. Entrar a [Meta Events Manager](https://business.facebook.com/events_manager).
2. Seleccionar el conjunto de datos (dataset) de Yogasto y abrir **Configuración**.
3. En **Orígenes de datos**, agregar un origen **Sitio web**.
4. Registrar el dominio `yogasto.co`.
5. Copiar el **ID del píxel** (un valor numérico). Ese valor es el que se
   configura como `META_PIXEL_ID`.
6. Si se usa el modo de prueba, revisar la pestaña **Probar eventos** antes de
   publicar la campaña.

No se requiere token de acceso de Meta en el navegador. Esta implementación no
envía eventos desde el servidor ni incluye credenciales en el frontend.

## 2. Configurar `META_PIXEL_ID`

La variable se lee en tiempo de ejecución. Si está vacía o no es numérica, el
pixel queda completamente desactivado y no se muestra el aviso de cookies.

### Desarrollo local

Copiar `.env.example` a `.env` y completar:

```sh
META_PIXEL_ID=123456789012345
```

Reiniciar el servidor después de cambiarla.

### Producción (Kamal)

1. Crear el secreto `META_PIXEL_ID` en GitHub Actions.
2. La variable ya está declarada en `env.secret` de `config/deploy.yml` y el
   workflow la escribe en `.kamal/secrets` antes del despliegue.
3. Para un despliegue manual, exportar `META_PIXEL_ID` en el entorno y copiar
   `.kamal/secrets.example` a `.kamal/secrets`.

Para desactivar la medición en producción basta con dejar el secreto vacío o
retirarlo. El layout no renderiza el pixel ni el aviso de consentimiento.

## 3. Consentimiento

El pixel es una tecnología no necesaria. Por eso:

- El aviso de cookies aparece solo cuando `META_PIXEL_ID` está configurado.
- Hasta que la persona elige **Aceptar**, no se renderiza el pixel ni se envía
  ningún evento publicitario.
- **Rechazar** guarda `yogasto_tracking_consent=denied` y mantiene el pixel
  apagado.
- **Aceptar** guarda `yogasto_tracking_consent=granted` y recarga la página para
  activar el pixel.
- El enlace **Configurar cookies** del pie de página borra la preferencia y
  vuelve a mostrar el aviso.

La cookie dura 180 días, es `SameSite=Lax` y se marca `Secure` en HTTPS. No se
usa fingerprinting ni se intenta evadir la decisión.

## 4. Eventos enviados

| Evento | Tipo | Cuándo se envía | Parámetros |
| --- | --- | --- | --- |
| `PageView` | Estándar | Una vez por navegación en páginas públicas de adquisición | Ninguno adicional |
| `ViewContent` | Estándar | Al visitar la landing, `/precios` o una página `/funciones/*` | `content_name`, `content_category`, `content_type` |
| `CompleteRegistration` | Estándar | Después de que Devise crea la cuenta correctamente | Ninguno |
| `FirstExpense` | Personalizado | Una sola vez, cuando se registra el primer gasto del usuario | Ninguno |
| `InitiateCheckout` | Estándar | Al enviar el formulario de compra de una membresía | `value`, `currency`, `num_items` |
| `Purchase` | Estándar | Solo cuando el pago queda confirmado como pagado | `value`, `currency` |

### PageView

Se emite desde `app/assets/javascripts/meta_pixel.js`. El servidor no incluye
un `PageView` inline; el módulo inicializa el pixel una vez y emite un solo
`PageView` por navegación. En navegaciones Turbo se escucha `turbo:load` y se
compara la URL para no duplicar la carga inicial.

No se emite `PageView` en páginas internas de la aplicación. Esto evita enviar
URLs de la app a Meta.

### ViewContent

Se emite solo en páginas de adquisición:

- `/` → landing.
- `/precios`, `/pricing`, `/prices` → pricing.
- `/funciones/*` y `/finanzas-personales-colombia` → features/landing.

No se emite en ayuda, legales, seguridad ni en páginas autenticadas.

### CompleteRegistration

Devise usa confirmación por correo. Para medir la conversión de adquisición se
considera completado el registro cuando la cuenta se crea correctamente. La
confirmación del correo es un paso posterior de activación y no se usa para el
evento.

- Se crea un `MetaPixelEvent` con `event_id = registration-<user_id>`.
- El evento se guarda en la sesión para entregarlo en la pantalla de
  confirmación pendiente (`/users/confirmation_pending`), incluso si el usuario
  aún no ha confirmado el correo.
- No se dispara si el formulario falla, si hay errores de validación ni al
  mostrar el formulario.
- El índice único de `event_id` impide duplicados.

### FirstExpense

Se registra desde un `after_commit` de `Transaction` para cubrir cualquier
canal de creación (formulario, importación, Gmail, WhatsApp, IA o API).

- Solo se registra si el gasto es el más antiguo del usuario.
- `event_id = first-expense-<user_id>` impide un segundo evento.
- Si el primer gasto se crea en segundo plano, el evento se entrega la próxima
  vez que el usuario abre una página autenticada.

### InitiateCheckout

Se emite en el navegador al enviar el formulario de compra (`plans#index` o
`plans#checkout`). No se emite solo por visitar la página de precios.

### Purchase

El evento se crea únicamente cuando el pago queda confirmado:

- Webhook aprobado de ePayco → `PaymentEngine::Webhooks::Process`.
- Verificación aprobada del estado del pago → `PaymentEngine::Payments::Verify`.

`event_id = purchase-<purchase_id>` deduplica webhooks repetidos y polls
repetidos. `PlansController#checkout_status` entrega el evento al navegador una
sola vez; después queda marcado como `delivered_at`.

Si la persona cierra el navegador antes de recibir la confirmación, el evento
queda pendiente y se entrega en la siguiente página autenticada. No se envía un
`Purchase` si el pago falla, se rechaza o sigue pendiente.

## 5. Privacidad

Nunca se envían a Meta:

- Montos de gastos o ingresos.
- Nombres de comercios ni descripciones.
- Nombres de categorías financieras.
- Saldos de cuentas.
- Números de tarjetas o cuentas bancarias.
- Contenido de correos o mensajes de WhatsApp.
- Movimientos financieros.

El modelo `MetaPixelEvent` valida una lista cerrada de parámetros por evento:
`CompleteRegistration` y `FirstExpense` no admiten parámetros personalizados, y
`Purchase` solo admite `value` y `currency` (precio de la membresía). `ViewContent`
envía únicamente `content_name`, `content_category` y `content_type` desde el
navegador; no se persisten datos financieros.

Las URLs de páginas internas no se envían porque el pixel no se carga allí. Las
páginas de confirmación de correo con token y recuperación de contraseña tampoco
cargan el pixel, para no exponer tokens de la URL. La pantalla de confirmación
pendiente no contiene tokens y solo entrega el `CompleteRegistration` ya
registrado tras crear la cuenta.

## 6. Verificación

### Meta Pixel Helper

1. Instalar la extensión **Meta Pixel Helper** en Chrome.
2. Aceptar el aviso de cookies en `https://yogasto.co`.
3. Visitar `/` y `/precios`. Debe aparecer un solo `PageView` y un
   `ViewContent` por página.
4. Crear una cuenta de prueba. Debe aparecer `CompleteRegistration` una sola vez.
5. Registrar el primer gasto. Debe aparecer `FirstExpense` una sola vez.
6. Recargar la página de gastos y confirmar que `FirstExpense` no se repite.

### Events Manager

1. Abrir **Probar eventos** y entrar a `https://yogasto.co`.
2. Confirmar que el origen sea el sitio web de Yogasto y que el evento llegue
   con el nombre esperado.
3. Revisar la columna **Deduplicación** si en el futuro se agrega Conversions
   API. Hoy todos los eventos son del navegador.

### Verificación local

```sh
bin/rails test test/integration/meta_pixel_tracking_test.rb
bin/rails test test/integration/payment_engine_webhooks_test.rb
bin/rails test test/integration/checkout_status_test.rb
bin/rails test test/models/meta_pixel_event_test.rb
npx playwright test playwright/meta_pixel.spec.js
```

Estas pruebas cubren:

- Pixel apagado sin `META_PIXEL_ID`.
- Inicialización con consentimiento y CSP.
- Bloqueo sin consentimiento.
- `CompleteRegistration` solo tras registro exitoso.
- `FirstExpense` solo en el primer gasto.
- `Purchase` solo tras pago aprobado y una sola entrega.
- Rechazo de parámetros con datos financieros.
- Un solo `PageView` y `ViewContent` por navegación, incluso tras `turbo:load`.

### Comprobar duplicados en la base de datos

```sh
bin/rails runner 'puts MetaPixelEvent.group(:event_id).having("count(*) > 1").count'
```

El resultado debe ser vacío. El índice único de `event_id` también lo impide a
nivel de base de datos.

## 7. Optimización de campañas

Orden recomendado para Meta Ads:

1. **CompleteRegistration**: objetivo principal del Reel de Facebook e
   Instagram. Mide registros reales.
2. **FirstExpense**: evento de activación. Úsalo cuando haya suficiente volumen
   para optimizar sin salir de la etapa de aprendizaje.
3. **Purchase**: úsalo para campañas de membresía, no para la campaña inicial de
   adquisición.

No optimizar por `PageView`: mide tráfico, no usuarios que empiezan a usar
Yogasto.

## 8. Limitaciones conocidas

- La entrega es del lado del navegador. Si una persona bloquea el script o
  cierra el navegador antes de la siguiente página, el evento puede no llegar.
- No se implementa Conversions API. Si en el futuro se agrega, usar el mismo
  `event_id` para deduplicar contra el pixel del navegador y mantener el token
  exclusivamente en el servidor.
- La política de privacidad y la página de seguridad deben mantenerse
  sincronizadas con esta implementación. El texto fuente está en
  `db/seeds/privacy_policy.rb` y `app/theme/theme.yml`; después de desplegar,
  actualizar la página publicada en Maglev (o volver a ejecutar el seeder) para
  que muestre el aviso de cookies y el proveedor de medición.
