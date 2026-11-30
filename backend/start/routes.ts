import limiter from '@adonisjs/limiter/services/main'
import router from '@adonisjs/core/services/router'

const HealthController = () => import('#controllers/health_controller')
const AccountsController = () => import('#controllers/accounts_controller')
const CatalogController = () => import('#controllers/catalog_controller')

const loginThrottle = limiter.define('login', ({ request }) =>
  limiter.allowRequests(12).every('1 minute').usingKey(`login:${request.ip()}`),
)
const registerThrottle = limiter.define('register', ({ request }) =>
  limiter.allowRequests(8).every('1 minute').usingKey(`register:${request.ip()}`),
)

router.get('/health', [HealthController, 'show'])
router.post('/auth/register', [AccountsController, 'register']).use(registerThrottle)
router.post('/auth/login', [AccountsController, 'login']).use(loginThrottle)
router.post('/auth/logout', [AccountsController, 'logout'])
router.get('/users/me', [AccountsController, 'show'])
router.patch('/users/me', [AccountsController, 'update'])

router.get('/movies', [CatalogController, 'nowShowing'])
router.get('/movies/upcoming', [CatalogController, 'upcoming'])
router.get('/movies/search', [CatalogController, 'search'])
router.get('/movies/:id', [CatalogController, 'show']).where('id', router.matchers.number())
router.get('/genres', [CatalogController, 'genres'])

const EngagementController = () => import('#controllers/engagement_controller')
const EventsController = () => import('#controllers/events_controller')
const NotificationsController = () => import('#controllers/notifications_controller')

router.get('/favorites', [EngagementController, 'listFavorites'])
router.post('/favorites', [EngagementController, 'addFavorite'])
router.delete('/favorites/:id', [EngagementController, 'removeFavorite']).where('id', router.matchers.number())
router.get('/movies/:id/reviews', [EngagementController, 'listReviews']).where('id', router.matchers.number())
router.post('/reviews', [EngagementController, 'createReview'])

router.get('/events', [EventsController, 'index'])
router.get('/events/:id', [EventsController, 'show']).where('id', router.matchers.number())
router.post('/events', [EventsController, 'create'])

router.get('/notifications', [NotificationsController, 'index'])
router.patch('/notifications/:id', [NotificationsController, 'markRead']).where('id', router.matchers.number())

const CinemaController = () => import('#controllers/cinema_controller')
const AdminController = () => import('#controllers/admin_controller')

router.get('/cinemas', [CinemaController, 'cinemas'])
router.get('/showtimes', [CinemaController, 'showtimes'])
router.get('/showtimes/:id/seats', [CinemaController, 'seats']).where('id', router.matchers.number())
router.post('/reservations', [CinemaController, 'reserve'])
router.get('/reservations/me', [CinemaController, 'reservations'])

router.group(() => {
  router.get('/summary', [AdminController, 'summary'])
  router.get('/movies', [AdminController, 'movies'])
  router.post('/movies', [AdminController, 'createMovie'])
  router.patch('/movies/:id', [AdminController, 'updateMovie']).where('id', router.matchers.number())
  router.delete('/movies/:id', [AdminController, 'deleteMovie']).where('id', router.matchers.number())
  router.get('/events', [EventsController, 'adminIndex'])
  router.post('/events', [EventsController, 'create'])
  router.patch('/events/:id', [EventsController, 'update']).where('id', router.matchers.number())
  router.delete('/events/:id', [EventsController, 'destroy']).where('id', router.matchers.number())
  router.get('/rooms', [AdminController, 'rooms'])
  router.post('/rooms', [AdminController, 'createRoom'])
  router.patch('/rooms/:id', [AdminController, 'updateRoom']).where('id', router.matchers.number())
  router.delete('/rooms/:id', [AdminController, 'deleteRoom']).where('id', router.matchers.number())
  router.get('/showtimes', [AdminController, 'showtimes'])
  router.post('/showtimes', [AdminController, 'createShowtime'])
  router.patch('/showtimes/:id', [AdminController, 'updateShowtime']).where('id', router.matchers.number())
  router.delete('/showtimes/:id', [AdminController, 'deleteShowtime']).where('id', router.matchers.number())
}).prefix('/admin')

const RadioController = () => import('#controllers/radio_controller')
const RecommendationsController = () => import('#controllers/recommendations_controller')

router.get('/radio/stations', [RadioController, 'stations'])
router.get('/radio/stations/:id/program', [RadioController, 'program']).where('id', router.matchers.number())
router.get('/movies/:id/soundtracks', [RadioController, 'soundtracks']).where('id', router.matchers.number())
router.get('/recommendations', [RecommendationsController, 'show'])
