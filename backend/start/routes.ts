import limiter from '@adonisjs/limiter/services/main'
import router from '@adonisjs/core/services/router'
import { middleware } from '#start/kernel'

const HealthController = () => import('#controllers/health_controller')
const AccountsController = () => import('#controllers/accounts_controller')
const CatalogController = () => import('#controllers/catalog_controller')
const EngagementController = () => import('#controllers/engagement_controller')
const EventsController = () => import('#controllers/events_controller')
const NotificationsController = () => import('#controllers/notifications_controller')
const CinemaController = () => import('#controllers/cinema_controller')
const AdminController = () => import('#controllers/admin_controller')
const RadioController = () => import('#controllers/radio_controller')
const RecommendationsController = () => import('#controllers/recommendations_controller')

const loginThrottle = limiter.define('login', ({ request }) =>
  limiter.allowRequests(12).every('1 minute').usingKey(`login:${request.ip()}`),
)
const registerThrottle = limiter.define('register', ({ request }) =>
  limiter.allowRequests(8).every('1 minute').usingKey(`register:${request.ip()}`),
)
const importThrottle = limiter.define('movie-import', ({ request }) =>
  limiter.allowRequests(20).every('1 minute').usingKey(`movie-import:${request.ip()}`),
)

const id = router.matchers.number()

// Public: anyone can browse the catalog, the programme and the radio. Importing only
// copies a film that TMDB already lists, so it is open to guests but throttled.
router.get('/health', [HealthController, 'show'])
router.post('/auth/register', [AccountsController, 'register']).use(registerThrottle)
router.post('/auth/login', [AccountsController, 'login']).use(loginThrottle)

router.get('/movies', [CatalogController, 'nowShowing'])
router.get('/movies/upcoming', [CatalogController, 'upcoming'])
router.get('/movies/search', [CatalogController, 'search'])
router.post('/movies/import', [CatalogController, 'import']).use(importThrottle)
router.get('/movies/:id', [CatalogController, 'show']).where('id', id)
router.get('/movies/:id/reviews', [EngagementController, 'listReviews']).where('id', id)
router.get('/movies/:id/soundtracks', [RadioController, 'soundtracks']).where('id', id)
router.get('/genres', [CatalogController, 'genres'])

router.get('/events', [EventsController, 'index'])
router.get('/events/:id', [EventsController, 'show']).where('id', id)

router.get('/cinemas', [CinemaController, 'cinemas'])
router.get('/showtimes', [CinemaController, 'showtimes'])
router.get('/showtimes/:id/seats', [CinemaController, 'seats']).where('id', id)

router.get('/radio/stations', [RadioController, 'stations'])
router.get('/radio/stations/:id/program', [RadioController, 'program']).where('id', id)

// Members: a valid bearer token is required.
router.group(() => {
  router.post('/auth/logout', [AccountsController, 'logout'])
  router.get('/users/me', [AccountsController, 'show'])
  router.patch('/users/me', [AccountsController, 'update'])

  router.get('/favorites', [EngagementController, 'listFavorites'])
  router.post('/favorites', [EngagementController, 'addFavorite'])
  router.delete('/favorites/:id', [EngagementController, 'removeFavorite']).where('id', id)
  router.post('/reviews', [EngagementController, 'createReview'])

  router.get('/notifications', [NotificationsController, 'index'])
  router.patch('/notifications/:id', [NotificationsController, 'markRead']).where('id', id)

  router.post('/reservations', [CinemaController, 'reserve'])
  router.get('/reservations/me', [CinemaController, 'reservations'])

  router.get('/recommendations', [RecommendationsController, 'show'])
}).use(middleware.auth())

// Administrators: a bearer token and the admin role are required.
router.group(() => {
  router.post('/events', [EventsController, 'create'])

  router.group(() => {
    router.get('/summary', [AdminController, 'summary'])
    router.get('/movies', [AdminController, 'movies'])
    router.post('/movies', [AdminController, 'createMovie'])
    router.patch('/movies/:id', [AdminController, 'updateMovie']).where('id', id)
    router.delete('/movies/:id', [AdminController, 'deleteMovie']).where('id', id)
    router.get('/events', [EventsController, 'adminIndex'])
    router.post('/events', [EventsController, 'create'])
    router.patch('/events/:id', [EventsController, 'update']).where('id', id)
    router.delete('/events/:id', [EventsController, 'destroy']).where('id', id)
    router.get('/rooms', [AdminController, 'rooms'])
    router.post('/rooms', [AdminController, 'createRoom'])
    router.patch('/rooms/:id', [AdminController, 'updateRoom']).where('id', id)
    router.delete('/rooms/:id', [AdminController, 'deleteRoom']).where('id', id)
    router.get('/showtimes', [AdminController, 'showtimes'])
    router.post('/showtimes', [AdminController, 'createShowtime'])
    router.patch('/showtimes/:id', [AdminController, 'updateShowtime']).where('id', id)
    router.delete('/showtimes/:id', [AdminController, 'deleteShowtime']).where('id', id)
  }).prefix('/admin')
}).use([middleware.auth(), middleware.admin()])
