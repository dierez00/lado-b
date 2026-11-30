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
