<?php

namespace App\Controller;

use App\Api\ApiPresenter;
use App\Dto\ShareListRequest;
use App\Dto\TodoListRequest;
use App\Entity\TodoList;
use App\Entity\User;
use App\Repository\TodoListRepository;
use App\Repository\UserRepository;
use App\Security\TodoListVoter;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\HttpKernel\Exception\UnprocessableEntityHttpException;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\CurrentUser;
use Symfony\Component\Security\Http\Attribute\IsGranted;

#[Route('/api/lists')]
final class TodoListController extends ApiController
{
    public function __construct(private readonly EntityManagerInterface $em)
    {
    }

    /** Listas que eu criei e as que foram compartilhadas comigo */
    #[Route('', name: 'api_lists_index', methods: ['GET'])]
    public function index(#[CurrentUser] User $user, TodoListRepository $lists): JsonResponse
    {
        return $this->json(array_map(
            fn (TodoList $list) => ApiPresenter::list($list, $user),
            $lists->findAccessibleBy($user),
        ));
    }

    /** Cria uma lista; quem cria é o dono */
    #[Route('', name: 'api_lists_create', methods: ['POST'])]
    public function create(#[CurrentUser] User $user, #[MapRequestPayload] TodoListRequest $data): JsonResponse
    {
        $list = new TodoList(trim($data->title), $user);
        $this->em->persist($list);
        $this->em->flush();

        return $this->json(
            ApiPresenter::list($list, $user, withTasks: true),
            Response::HTTP_CREATED,
            ['Location' => $this->generateUrl('api_lists_show', ['id' => $list->getId()])],
        );
    }

    /** Detalhes da lista com as tarefas */
    #[Route('/{id}', name: 'api_lists_show', requirements: ['id' => '\d+'], methods: ['GET'])]
    #[IsGranted(TodoListVoter::VIEW, subject: 'list')]
    public function show(TodoList $list, #[CurrentUser] User $user): JsonResponse
    {
        return $this->json(ApiPresenter::list($list, $user, withTasks: true));
    }

    /** Apaga a lista e as tarefas dela (só o dono) */
    #[Route('/{id}', name: 'api_lists_delete', requirements: ['id' => '\d+'], methods: ['DELETE'])]
    #[IsGranted(TodoListVoter::DELETE, subject: 'list')]
    public function delete(TodoList $list): Response
    {
        $this->em->remove($list);
        $this->em->flush();

        return new Response(null, Response::HTTP_NO_CONTENT);
    }

    /** Compartilha a lista com outro usuário pelo e-mail (só o dono) */
    #[Route('/{id}/share', name: 'api_lists_share', requirements: ['id' => '\d+'], methods: ['POST'])]
    #[IsGranted(TodoListVoter::SHARE, subject: 'list')]
    public function share(
        TodoList $list,
        #[CurrentUser] User $user,
        #[MapRequestPayload] ShareListRequest $data,
        UserRepository $users,
    ): JsonResponse {
        $target = $users->findOneByEmail($data->email);
        if (null === $target) {
            throw new NotFoundHttpException('Usuário não encontrado.');
        }
        if ($list->isOwnedBy($target)) {
            throw new UnprocessableEntityHttpException('Você já é o dono desta lista.');
        }

        $list->shareWith($target);
        $this->em->flush();

        return $this->json(ApiPresenter::list($list, $user));
    }
}
