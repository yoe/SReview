PYTHON ?= python3
PERL ?= perl
MKDOCS ?= mkdocs
ROOT := $(abspath ..)

.PHONY: install generate build serve clean

install:
	$(PYTHON) -m pip install -r requirements-docs.txt

generate:
	cd $(ROOT) && $(PERL) docs/tools/gen-config-reference.pl
	cd $(ROOT) && $(PERL) docs/tools/gen-cli-reference.pl \
		--module lib/SReview/Schedule/Yaml.pm \
		--output docs/reference/schedule/yaml.md \
		--module lib/SReview/Schedule/Penta.pm \
		--output docs/reference/schedule/penta.md \
		--module lib/SReview/Schedule/Wafer.pm \
		--output docs/reference/schedule/wafer.md \
		--module lib/SReview/Files/Factory.pm \
		--output docs/developer/internal-api/files/factory.md \
		--module lib/SReview/Files/Collection/Base.pm \
		--output docs/developer/internal-api/files/collection.md \
		--module lib/SReview/Files/Access/Base.pm \
		--output docs/developer/internal-api/files/access.md \
		--module lib/SReview/Talk.pm \
		--output docs/developer/internal-api/talk/index.md \
		--module lib/SReview/Talk/State.pm \
		--output docs/developer/internal-api/talk/state.md \
		--module lib/SReview/Talk/Progress.pm \
		--output docs/developer/internal-api/talk/progress.md \
		--module lib/SReview/Config.pm \
		--output docs/developer/internal-api/config/config.md \
		--module lib/SReview/Config/Common.pm \
		--output docs/developer/internal-api/config/common.md \
		--module lib/SReview/Schedule/Base.pm \
		--output docs/developer/internal-api/schedule/base.md \
		--module lib/SReview/Schedule/Base/Event.pm \
		--output docs/developer/internal-api/schedule/event.md \
		--module lib/SReview/Schedule/Base/Talk.pm \
		--output docs/developer/internal-api/schedule/talk.md \
		--module lib/SReview/Schedule/Base/Room.pm \
		--output docs/developer/internal-api/schedule/room.md \
		--module lib/SReview/Schedule/Base/Track.pm \
		--output docs/developer/internal-api/schedule/track.md \
		--module lib/SReview/Schedule/Base/Speaker.pm \
		--output docs/developer/internal-api/schedule/speaker.md \
		--module lib/SReview/Access.pm \
		--output docs/developer/internal-api/access.md \
		--module lib/SReview/API.pm \
		--output docs/developer/internal-api/api.md \
		--module lib/SReview/API/Helpers.pm \
		--output docs/developer/internal-api/api-helpers.md \
		--module lib/SReview/Credits.pm \
		--output docs/developer/internal-api/credits.md \
		--module lib/SReview/Db.pm \
		--output docs/developer/internal-api/db.md \
		--module lib/SReview/Dispatch.pm \
		--output docs/developer/internal-api/dispatch.md \
		--module lib/SReview/Web.pm \
		--output docs/developer/internal-api/web.md \
		--module lib/SReview/Files/Base.pm \
		--output docs/developer/internal-api/files/base.md \
		--module lib/SReview/Web/Controller/Admin.pm \
		--output docs/developer/internal-api/controllers/admin.md \
		--module lib/SReview/Web/Controller/Config.pm \
		--output docs/developer/internal-api/controllers/config.md \
		--module lib/SReview/Web/Controller/CreditPreviews.pm \
		--output docs/developer/internal-api/controllers/credit-previews.md \
		--module lib/SReview/Web/Controller/Event.pm \
		--output docs/developer/internal-api/controllers/event.md \
		--module lib/SReview/Web/Controller/Finalreview.pm \
		--output docs/developer/internal-api/controllers/finalreview.md \
		--module lib/SReview/Web/Controller/Inject.pm \
		--output docs/developer/internal-api/controllers/inject.md \
		--module lib/SReview/Web/Controller/Review.pm \
		--output docs/developer/internal-api/controllers/review.md \
		--module lib/SReview/Web/Controller/Room.pm \
		--output docs/developer/internal-api/controllers/room.md \
		--module lib/SReview/Web/Controller/Schedule.pm \
		--output docs/developer/internal-api/controllers/schedule.md \
		--module lib/SReview/Web/Controller/Speaker.pm \
		--output docs/developer/internal-api/controllers/speaker.md \
		--module lib/SReview/Web/Controller/Talk.pm \
		--output docs/developer/internal-api/controllers/talk.md \
		--module lib/SReview/Web/Controller/Track.pm \
		--output docs/developer/internal-api/controllers/track.md \
		--module lib/SReview/Web/Controller/User.pm \
		--output docs/developer/internal-api/controllers/user.md \
		--module lib/SReview/Web/Controller/Volunteer.pm \
		--output docs/developer/internal-api/controllers/volunteer.md
	cd $(ROOT) && $(PERL) docs/tools/gen-openapi-reference.pl

build: generate
	cd $(ROOT) && $(MKDOCS) build --strict

serve:
	cd $(ROOT) && $(MKDOCS) serve

clean:
	rm -rf $(ROOT)/site
