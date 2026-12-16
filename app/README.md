# Aurora — app (Flutter)

App de Aurora para Android, iOS y web. Habla con el backend de `../backend`.

## Qué hay en esta etapa

- Bienvenida, crear cuenta (16 años o más; aviso para 16–17 años) e iniciar sesión.
- Flujo de la primera vez, en el orden que marca el backend (`/cuenta/estado`):
  verificar INE (pendiente del proveedor) → términos y privacidad → cuestionario inicial
  (PHQ-9/ASQ y GAD-7, con preguntas complementarias) → avatar.
- Pantalla principal con 5 pestañas (Inicio, Chat, Agenda, Juegos, Perfil). Chat, Agenda y Juegos dicen "Próximamente".
- Botón de emergencia en todas las pantallas después de iniciar sesión: pide confirmación, llama a la línea de crisis
  (o al 911 si todavía no hay número), registra la alerta y pregunta si se avisa a los contactos por SMS.
  Si no hay internet, usa la línea y los contactos guardados en el celular.
- La sesión se guarda cifrada en el celular y el token se renueva solo.

## Correrla en tu laptop

1. Arranca el backend (ver `../backend/README.md`). Para desarrollo, en `backend/.env` puedes poner:
   ```
   REQUERIR_INE=false
   ```
   y, si todavía no cargaste los textos oficiales de los cuestionarios:
   ```
   REQUERIR_CUESTIONARIO=false
   ```
2. En otra terminal:
   ```
   cd app
   flutter pub get
   flutter run -d chrome
   ```
   En el emulador de Android: `flutter run` (la app usa `http://10.0.2.2:8000`, que es tu laptop vista desde el emulador).
3. Para usar otro servidor: `flutter run --dart-define=API_URL=http://IP:8000`.

## Pruebas

```
flutter analyze
flutter test
```
