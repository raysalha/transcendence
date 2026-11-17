import { Router } from "express";

import loginRouter from "./auth/login.js";
import registerRouter from "./auth/register.js";
import guestRouter from "./auth/guest.js";
import refreshRouter from "./auth/refresh.js";
import oauthRouter from "./auth/oauth.js";
import sessionsRouter from "./auth/sessions.js";
import twoFactorRouter from "./auth/twofactor.js";

const router = Router();

router.use(loginRouter);
router.use(registerRouter);
router.use(guestRouter);
router.use(refreshRouter);
router.use(oauthRouter);
router.use(sessionsRouter);
router.use(twoFactorRouter);

export default router;
