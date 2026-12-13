/// Historial de versiones de AgroLink (la más reciente primero).
/// Al sacar una versión nueva: agrégala arriba y sube `version:` en pubspec.yaml.
class AppRelease {
  const AppRelease({required this.version, required this.date, required this.title, required this.changes});

  final String version;
  final String date;
  final String title;
  final List<String> changes;
}

const appReleases = <AppRelease>[
  AppRelease(
    version: '1.6.0',
    date: '12 dic 2026',
    title: 'Pago en la app',
    changes: [
      'Ya puedes pagar dentro de AgroLink: tu pago queda retenido y se le entrega al vendedor cuando los dos confirman la entrega con su código',
      'Dos códigos: el vendedor escribe el tuyo y tú escribes el de él; hasta entonces el dinero no se mueve',
      'AgroLink cobra 5% de comisión sobre la compra, que se le descuenta al vendedor al liberar el pago',
      'Al publicar puedes indicar que tú llevas el pedido y cuánto cobras por el viaje; el comprador lo elige al ofertar',
      'Las ofertas por kilo ahora preguntan cuántos kilos quieres, con lo disponible a la vista y el total desglosado',
      'Inicio separa «Destacados» (pagados) de «Tops de la semana» (por mérito propio)',
      'En computadora, la barra lateral marca el apartado en el que estás y ya no reinicia la página al tocarlo',
    ],
  ),
  AppRelease(
    version: '1.5.2',
    date: '2 dic 2026',
    title: 'Borrar chats',
    changes: [
      'Ya puedes borrar chats: desliza a la izquierda, mantén presionado o usa el botón de basura dentro del chat',
      'Se borra solo para ti; si te vuelven a escribir, el chat reaparece con lo nuevo',
    ],
  ),
  AppRelease(
    version: '1.5.1',
    date: '2 dic 2026',
    title: 'Web para computadora',
    changes: [
      'En computadora, todas las pantallas muestran la barra lateral y usan el ancho de la pantalla, sin franjas a los lados',
      'Entrar y registrarse en computadora: panel de la marca a la izquierda y el formulario a la derecha',
      'Se arregló el cuadro de calificar, que salía con fondo blanco y letras blancas',
    ],
  ),
  AppRelease(
    version: '1.5.0',
    date: '2 dic 2026',
    title: 'Estadísticas',
    changes: [
      'Nueva sección Estadísticas en tu perfil: ingresos y ventas por mes, ticket promedio, compras, conversión, ventas por categoría, estado de tus ventas y tus publicaciones con mejor desempeño',
    ],
  ),
  AppRelease(
    version: '1.4.0',
    date: '1 dic 2026',
    title: 'Bienvenida',
    changes: [
      'Recorrido corto la primera vez que abres la app: señala buscar, categorías, avisos, publicar, mensajes y perfil',
    ],
  ),
  AppRelease(
    version: '1.3.0',
    date: '29 nov 2026',
    title: 'Moderación y ubicación',
    changes: [
      'Al abrir la app se señala dónde activar tu ubicación',
      'Al equipo de moderación lo invita el dueño de AgroLink: aviso en pantalla, aceptar y dictar el PIN',
      'Avisos urgentes para moderadores: publicaciones por revisar, reportes, disputas, verificaciones y destacados',
      'Íconos propios y color rojo para Talabartería y equipo',
    ],
  ),
  AppRelease(
    version: '1.2.0',
    date: '28 nov 2026',
    title: 'Talabartería y equipo',
    changes: [
      'Nueva sección Talabartería y equipo: sillas de montar, arreos, botas, sombreros, cintos, ropa vaquera, herramientas, equipo ganadero, maquinaria y equipo apícola',
      'Aviso dentro de la app cuando sale una versión nueva, con botón para descargarla',
      'Las actualizaciones se instalan encima de la versión anterior',
    ],
  ),
  AppRelease(
    version: '1.1.0',
    date: '27 nov 2026',
    title: 'Versión web y perfiles',
    changes: [
      'AgroLink en la computadora, a pantalla completa, con descarga de la app para Android',
      'Perfil de cada vendedor con todas sus publicaciones',
      'Recomendados al final de cada publicación',
    ],
  ),
  AppRelease(
    version: '1.0.0',
    date: '27 nov 2026',
    title: 'Versión completa',
    changes: [
      'Confirmar el correo con un código al crear la cuenta; correos con el diseño de AgroLink',
      'Mis borradores: se guardan en el teléfono y vencen a los 7 días',
      'Editar publicación: agregar, quitar y elegir portada de fotos',
      'Reactivar publicaciones archivadas (pasan a revisión); editar título o descripción también',
      'Documentos reales en las publicaciones, visibles para compradores',
      'Aviso de felicitación al verificar la cuenta y motivo al rechazarla',
      'Inicio muestra tu ubicación real y se actualiza al moverte',
      'Ofertas por turno, confirmación al aceptar y acceso a la operación y PIN desde el chat',
      'Equipo de moderación administrado por el dueño de AgroLink',
    ],
  ),
  AppRelease(
    version: '0.7.0',
    date: '27 nov 2026',
    title: 'Confianza y rendimiento',
    changes: [
      'Ubicación compartida en el chat',
      'Disputas de operaciones',
      'Aviso de privacidad, términos y eliminar cuenta',
      'Símbolos propios de la marca en lugar de emojis',
      'App más fluida y sin desbordes en pantalla',
    ],
  ),
  AppRelease(
    version: '0.6.0',
    date: '26 nov 2026',
    title: 'Entregas seguras',
    changes: [
      'Entrega confirmada con PIN',
      'Cancelar compra con motivo',
      'Moderación de cuentas: advertir, sancionar o eliminar',
      'Reputación del vendedor con reseñas',
      'Publicar sin datos repetidos y con reglas por categoría',
    ],
  ),
  AppRelease(
    version: '0.5.0',
    date: '15 nov 2026',
    title: 'Operaciones',
    changes: [
      'Seguimiento de pago y entrega',
      'Calificaciones después de comprar',
      'Vista previa de publicaciones en revisión',
      'Feed por páginas y búsqueda más rápida',
    ],
  ),
  AppRelease(
    version: '0.4.0',
    date: '22 oct 2026',
    title: 'Nueva apariencia',
    changes: [
      'Recuperar contraseña con código',
      'Paleta oscura',
      'Estado, municipio y CP con el GPS al publicar',
    ],
  ),
  AppRelease(
    version: '0.3.0',
    date: '7 oct 2026',
    title: 'Lista para producción',
    changes: [
      'Verificación de vendedor',
      'Perfil editable con cifras reales',
      'Registro por correo',
      'Reportar vendedores y usuarios; moderación previa al publicar',
      'API en línea en Render',
    ],
  ),
  AppRelease(
    version: '0.2.0',
    date: '6 oct 2026',
    title: 'Chat y moderación',
    changes: [
      'Favoritos',
      'Chat y ofertas',
      'Mis compras y ventas',
      'Notificaciones y avisos push',
      'Verificación en dos pasos',
      'Búsquedas guardadas',
      'Configuración',
    ],
  ),
  AppRelease(
    version: '0.1.0',
    date: '28 sep 2026',
    title: 'Primera versión',
    changes: [
      'Diseño rústico y logo oficial',
      'Publicaciones de animales, apicultura y agricultura',
      'Conexión a la API de AgroLink',
    ],
  ),
];

String get currentAppVersion => appReleases.first.version;
